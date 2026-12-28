#!/usr/bin/env bash
#
# Makes the kind cluster of test/kind.yaml, applies a rendered platform, tests its
# network and removes the cluster.
#
#   test/cluster.sh [-k] [<directory>]
#
#   -k           keep the cluster
#   <directory>  what holos render platform wrote; deploy when not given
#
# It needs docker, kind and kubectl.

set -euo pipefail

keep=
while getopts k opt; do
	case $opt in
	k) keep=yes ;;
	*) exit 2 ;;
	esac
done
shift $((OPTIND - 1))
deploy=${1:-deploy}
here=$(dirname "${BASH_SOURCE[0]}")

step() {
	printf '%4ds  %s\n' "$SECONDS" "$*"
}

fail() {
	step "FAIL: $*" >&2
	exit 1
}

# retry <seconds> <command> runs the command until it succeeds. After that time it
# prints the command's last output and fails.
retry() {
	local end=$((SECONDS + $1)) out
	shift
	until out=$("$@" 2>&1); do
		if ((SECONDS >= end)); then
			printf '%s\n' "$out" >&2
			return 1
		fi
		sleep 3
	done
}

# from <namespace> <command> runs the command in the client of the namespace.
from() {
	kubectl exec --namespace "$1" client -- "${@:2}"
}

dns_answers() {
	[[ $(from test-outside dig +short +time=2 +tries=1 kubernetes.default.svc.cluster.local) == "$api" ]]
}

rolled_out() {
	local workloads kind namespace name
	workloads=$(kubectl get deployments,daemonsets --all-namespaces --no-headers \
		--output custom-columns=:kind,:metadata.namespace,:metadata.name) || return
	while read -r kind namespace name; do
		kubectl rollout status --timeout=1s --namespace "$namespace" "$kind/$name" || return
	done <<<"$workloads"
}

# refused succeeds when the server closes the connection, which is curl's error 52 or
# 56. A timeout is a broken network, and no refusal.
refused() {
	local code=0
	from test-outside curl --silent --show-error --max-time 5 "$server" || code=$?
	((code == 52 || code == 56))
}

shopt -s nullglob
manifests=("$deploy"/*/*.yaml)
((${#manifests[@]})) || fail "$deploy has no <component>/<file>.yaml"

cluster=$(sed -n 's/^name: //p' "$here/kind.yaml")
clusters=$(kind get clusters)
if grep -qx "$cluster" <<<"$clusters"; then
	fail "the kind cluster $cluster exists already; to remove it: kind delete cluster --name $cluster"
fi

tmp=$(mktemp -d)
export KUBECONFIG=$tmp/kubeconfig # leaves the user's own file alone

finish() {
	local code=$?
	trap '' INT
	if ((code)) && [[ -s $KUBECONFIG ]]; then
		kubectl get nodes,pods --all-namespaces --output wide || true
		kubectl get events --all-namespaces --field-selector type=Warning --sort-by .lastTimestamp | tail -n 30 || true
	fi >&2
	if [[ $keep ]]; then
		step "kept the cluster; to use it: kind export kubeconfig --name $cluster"
	elif ! kind delete cluster --name "$cluster"; then
		step "FAIL: the cluster $cluster is not removed" >&2
		code=1
	fi
	rm -rf "$tmp"
	exit "$code"
}
trap finish EXIT
trap 'exit 130' INT

kind create cluster --name "$cluster" --config "$here/kind.yaml"
api=$(kubectl get service kubernetes --output jsonpath='{.spec.clusterIP}')
step "made the cluster"

# Nothing orders the installation, so an object can come before its CRD, its
# namespace or its webhook. Apply everything until there is no error.
retry 600 kubectl apply --server-side "${manifests[@]/#/--filename=}" ||
	fail "the platform does not apply"
step "applied the platform"

kubectl wait --for=condition=Ready nodes --all --timeout=5m >/dev/null ||
	fail "a node is not Ready"
step "both nodes are Ready"

retry 60 kubectl apply --filename "$here/outside.yaml" || fail "outside.yaml does not apply"
kubectl wait --for=condition=Ready pod/client --namespace test-outside --timeout=3m >/dev/null ||
	fail "a pod does not start"
retry 120 dns_answers || fail "CoreDNS does not answer"
step "CoreDNS answers"

retry 600 rolled_out || fail "a component is not ready"
step "every component is ready"

server=http://server.test-mesh/data/
retry 60 kubectl apply --filename "$here/mesh.yaml" || fail "mesh.yaml does not apply"
kubectl wait --for=condition=Ready pods --all --namespace test-mesh --timeout=3m >/dev/null ||
	fail "a pod in the mesh does not start"
# The outside client gets an answer first, so that only the policy can explain the
# refusal.
retry 60 from test-outside curl --fail --silent --show-error --max-time 5 "$server" ||
	fail "the server does not answer a client outside the mesh"
retry 60 kubectl apply --filename "$here/strict.yaml" || fail "strict.yaml does not apply"
retry 60 refused || fail "the server does not refuse a client outside the mesh"
step "a client outside the mesh is refused"
retry 60 from test-mesh curl --fail --silent --show-error --max-time 5 "$server" ||
	fail "the server does not answer a client in the mesh"
step "two pods talk over mTLS"

want=$(kubectl exec --namespace test-mesh server -- sha256sum /data/large)
got=$(from test-mesh sh -c "curl --fail --silent --show-error --max-time 120 ${server}large | sha256sum")
[[ ${got%% *} == "${want%% *}" ]] || fail "a transfer of 200 MiB between the nodes does not complete"
step "a transfer of 200 MiB between the nodes completes"

step "PASS"
