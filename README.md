# Shoal

A small local Kubernetes cluster that is built only from the signed CUE module
packages of [holos-run/foundation](https://github.com/holos-run/foundation). It
is the first proof of that package format, and its scope is the networking layer:
Cilium and Istio, with the CoreDNS, Gateway API and cert-manager that they share.

It uses the component packages one by one for now. A meta-package that holds all
of them comes later.

## Render

It needs `holos` from the `main` branch, since no release has `holos module check`
yet:

```shell
go install github.com/holos-run/holos/cmd/holos@main
```

Check the signatures of the packages, and render the platform into `deploy/`:

```shell
export CUE_REGISTRY=packages.holos.run=quay.io/holos-run
holos module check
holos render platform
```

## Test

```shell
test/cluster.sh
```

The script makes a kind cluster of two nodes named `shoal`, applies `deploy/`,
tests it and removes the cluster, in about five minutes. It needs Docker,
[kind](https://kind.sigs.k8s.io) and kubectl. It leaves your kubeconfig alone, and
stops when a kind cluster named `shoal` exists already. Every pull request runs it
on GitHub too.

It passes when:

- both nodes are Ready, and our CoreDNS answers a pod
- every Deployment and DaemonSet is ready
- two pods on different nodes talk over mTLS, and a client outside the mesh is
  refused
- a transfer of 200 MiB between the nodes arrives unchanged

The cluster comes without a CNI, kube-proxy and CoreDNS, since the platform
provides them. Nothing orders the installation, so the script applies everything
again until there is no error.

`test/cluster.sh -k` keeps the cluster. Another directory than `deploy` can follow,
such as the render of a package that is not released yet.

## Files

| Path | What it is |
| --- | --- |
| `components.cue` | the components of the cluster, and the values that this site gives them |
| `cue.mod/module.cue` | the version of each package |
| `cue.mod/holos.keys` | the foundation's public key |
| `cue.mod/holos.sum` | what `holos module check` verified |
| `platform/`, `component/` | what `holos render platform` loads |
| `test/` | the kind cluster, the script and its test pods |

## License

[Apache-2.0](LICENSE)
