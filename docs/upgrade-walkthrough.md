# Two upgrades, step by step

This page takes two new upstream versions from their projects to a running Shoal
cluster. You run each command by hand and compare what you see.

1. [Istio 1.30.10 to 1.31.6](#upgrade-1-istio-131). Four packages go up together, and
   nothing else changes.
2. [CoreDNS, raised by one meta-package alone](#upgrade-2-coredns-past-a-range). The new
   version is outside the range that another meta-package supports, and the tools stop
   you until you test it and widen the range.

> [!NOTE]
> Both upgrades were done on 2026-12-28, and Shoal is past them now. The page stands as the
> example for the next ones, so its versions, tags and digests are those of that day. The
> names of the files in `deploy/` are the ones since `foundation-shoal` v0.4.0. Before, the
> `Deployment` of istiod was in `deployment-istiod.yaml`.

A new version always goes the same way:

| Step | Where | What you do |
| --- | --- | --- |
| Convert | `foundation` | A job on GitHub makes the new package from upstream and opens a pull request. |
| Release | `foundation` | You merge it and push a tag. A job on GitHub publishes and signs the package. |
| Raise | `foundation` | `holos module update` tests the package in a meta-package. You merge and release that too. |
| Use | `shoal` | You take the new `foundation-shoal`, read the rendered change in a pull request and apply it. |

Plan about two hours for the first upgrade and one and a half for the second. Most of it
is waiting for tests. You can stop after any numbered step and go on later. From
1.6 to 1.8, and during 2.6, keep the cluster running.

This page is for the maintainer of both repositories. If you use the packages in a
cluster of your own, you need only the steps
[1.6](#16-take-the-new-version-into-shoal) and
[1.7](#17-apply-it-to-the-running-cluster), with your cluster in the place of Shoal.

## Before you start

### Rights

- Write access to [holos-run/foundation](https://github.com/holos-run/foundation) and
  [holos-run/shoal](https://github.com/holos-run/shoal).
- The right to make a release tag in `foundation`. Only the maintainer has it.
- A GPG key that Git signs with and that your GitHub account knows. Both repositories
  refuse a commit without a signature.

You need no login for Quay.io. The packages are public, and the login that publishes them
is a secret of the release job.

### Tools

| Tool | Version | To see yours |
| --- | --- | --- |
| [Go](https://go.dev/doc/install) | 1.27.1 or later | `go version` |
| [CUE](https://cuelang.org/docs/introduction/installation/) | 0.17.1 or later | `cue version` |
| [GitHub CLI](https://cli.github.com), logged in | 2 | `gh --version`, `gh auth status` |
| Docker, running | | `docker version` |
| [kind](https://kind.sigs.k8s.io) | 0.33.0 | `kind version` |
| [kubectl](https://kubernetes.io/docs/tasks/tools/) | 1.33 or later | `kubectl version --client` |

Also Git, `curl` and `perl`, which macOS and most Linux systems have.

### Install holos

The commands of this page need `holos` v0.109.0 or later. This installs it with Go, and
replaces a `holos` that `go install` put in the same place before. The
[README](../README.md#render) has the ways without Go.

```shell
go install github.com/holos-run/holos/cmd/holos@v0.109.0
```

Look for the new command. If it is missing, another `holos` comes first in your `PATH`, or
the directory `bin` in the output of `go env GOPATH` is not in it.

```shell
holos module update --help
```

```text
Raise components of a meta-package, and record that they were tested.
```

### Clone both repositories

The commands of this page use the directory `~/shoal-upgrade`, with the two clones beside
each other.

```shell
mkdir ~/shoal-upgrade
cd ~/shoal-upgrade
gh repo clone holos-run/foundation
gh repo clone holos-run/shoal
```

### In every new terminal

`CUE_REGISTRY` tells CUE and holos where the packages are. `KUBECONFIG` keeps this cluster
out of your own Kubernetes configuration.

```shell
export CUE_REGISTRY=packages.holos.run=quay.io/holos-run
export KUBECONFIG=$HOME/shoal-upgrade/kubeconfig
```

### One cluster at a time

Several steps make a kind cluster named `shoal`, test it and remove it. They stop when a
cluster with this name exists. Look for one now:

```shell
kind get clusters
```

If `shoal` is in the list and you don't need it, remove it with
`kind delete cluster --name shoal`.

## Upgrade 1: Istio 1.31

### 1.1 Find the version

This page uses 1.31.6, the newest 1.31 on 2026-12-28. See if there is a newer one:

```shell
gh release list -R istio/istio -L 60 | grep 'Istio 1.31'
```

Stay on 1.31 even when a 1.32 is there. The nodes' part of Istio, `istio-cni` and
`ztunnel`, works with a control plane that is at most one minor version newer. Read the
[upgrade notes of 1.31](https://istio.io/latest/news/releases/1.31.x/announcing-1.31/upgrade-notes/)
too. Nothing in them needs a change in Shoal.

The conversion wants the SHA-256 of each chart. Run it once on your computer without them,
and it prints what it found:

```shell
cd ~/shoal-upgrade/foundation
go run ./cmd/holospkg convert -package packages/istio-base,packages/istiod,packages/istio-cni,packages/ztunnel -version 1.31.6
```

```text
holospkg: packages/istio-base: no digest given for https://blob.istio.io/istio-release/charts/base-1.31.6.tgz: its SHA-256 is 78087249971680a0518e43394d4c371e35c07b6fcbda455c63fcd7af1dd7bae7, so check it and give it
packages/istiod: no digest given for https://blob.istio.io/istio-release/charts/istiod-1.31.6.tgz: its SHA-256 is edcccc4801e8aa83a1a671aaf5abf9d3ebba1272b8700511020efd8327faea0d, so check it and give it
packages/istio-cni: no digest given for https://blob.istio.io/istio-release/charts/cni-1.31.6.tgz: its SHA-256 is 1068f6b6779906e46ea1f48f1b79008c95f8103abc9158bb748439edfacde6cd, so check it and give it
packages/ztunnel: no digest given for https://blob.istio.io/istio-release/charts/ztunnel-1.31.6.tgz: its SHA-256 is a3f17ef2810159b5f301b5e8f060d73d300522bab098fe2652f00cf8cdd30910, so check it and give it
exit status 1
```

It ends with an error on purpose, and changes no file. For 1.31.6 the four digests must be
the ones above. For a newer version, use your four digests in the next command, in the same
order, and your version in the place of 1.31.6 in all of upgrade 1.

### 1.2 Convert the four packages

Istio's four packages have the same upstream version, so one run takes them all:

```shell
cd ~/shoal-upgrade/foundation
gh workflow run convert.yml -f package=istio-base,istiod,istio-cni,ztunnel -f version=1.31.6 -f sha256=78087249971680a0518e43394d4c371e35c07b6fcbda455c63fcd7af1dd7bae7,edcccc4801e8aa83a1a671aaf5abf9d3ebba1272b8700511020efd8327faea0d,1068f6b6779906e46ea1f48f1b79008c95f8103abc9158bb748439edfacde6cd,a3f17ef2810159b5f301b5e8f060d73d300522bab098fe2652f00cf8cdd30910
```

It takes about three minutes. Repeat this until the first run in the list, the one that
started just now by its `AGE`, has a green `✓`:

```shell
gh run list -w convert.yml -L 3
```

Then open the pull request in your browser:

```shell
gh pr view convert/istio-base-istiod-istio-cni-ztunnel-1.31.6 --web
```

GitHub does not start the checks of a pull request that a job opened. Press **Approve
workflows to run** at the bottom of the page. The checks `dco / dco` and `test` start and
take about a minute.

Now review it:

- The description has one part for each package. Each says how many objects it has, and that
  they are the same as upstream: 18, 16, 9 and 2.
- 34 files change. In every `package.yaml` only `version` and `sha256` do.
- `images.gen.yaml` of `istiod`, `istio-cni` and `ztunnel` has the new images. The conversion
  asked the registry for the digest of each, and wrote it there and into the objects, so you
  look up no digest by hand. The tags end in `1.31.6-distroless`.
- Most of the rest is version labels, the images, and new fields in Istio's CRDs.

When both checks are green, merge it:

```shell
gh pr merge convert/istio-base-istiod-istio-cni-ztunnel-1.31.6 --merge --delete-branch
```

### 1.3 Release the four packages

A release is a tag, `<package>/vX.Y.Z`. The version is the package's own and not Istio's.
`istio-base` is at v0.2.0 and the other three are at v0.2.1. A new minor version of
upstream gets a new minor version here, so this is v0.3.0 for all four.

> [!WARNING]
> A tag starts a real release, and nobody can move or delete it. Look at the last commit
> first. It must be the merge of step 1.2.

```shell
cd ~/shoal-upgrade/foundation
git switch main
git pull
git fetch --tags
git log --oneline -1
```

This pushes one tag after the other. GitHub starts no release when more than three tags
arrive in one push.

```shell
for p in istio-base istiod istio-cni ztunnel; do git tag -s $p/v0.3.0 -m "$p v0.3.0" origin/main && git push origin $p/v0.3.0; done
```

Each release takes two to four and a half minutes. Repeat this until your four tags
are in the column `BRANCH`, each with a green `✓`. A narrow terminal cuts the names off, so
make it wide.

```shell
gh run list -w release.yml -L 4
```

`network-istio` can see them now:

```shell
cd ~/shoal-upgrade/foundation/packages/network-istio
holos module outdated
```

```text
COMPONENT                         VERSION  UPSTREAM  NEWER   UPSTREAM  RANGE
packages.holos.run/istio-base@v0  v0.2.0   1.30.10   v0.3.0  1.31.6    outside packages.holos.run/network-istio@v0
packages.holos.run/istio-cni@v0   v0.2.1   1.30.10   v0.3.0  1.31.6    outside packages.holos.run/network-istio@v0
packages.holos.run/istiod@v0      v0.2.1   1.30.10   v0.3.0  1.31.6    outside packages.holos.run/network-istio@v0
packages.holos.run/ztunnel@v0     v0.2.1   1.30.10   v0.3.0  1.31.6    outside packages.holos.run/network-istio@v0
```

`outside` means that `network-istio` does not say yet that it supports Istio 1.31. You
change that next, after a test.

### 1.4 Raise them in network-istio

`holos module update` renders a copy of Shoal with the new packages and runs Shoal's
cluster test on it. It takes five to six minutes, and about seven on a busy computer.

```shell
cd ~/shoal-upgrade/foundation
git switch -c network-istio-1.31
cd packages/network-istio
holos module update --site ../../../shoal istio-base istiod istio-cni ztunnel
```

It ends like this:

```text
 283s  PASS
Deleting cluster "shoal" ...
Deleted nodes: ["shoal-control-plane" "shoal-worker"]
wrote the tested versions to cue.mod/module.cue
warning: packages.holos.run/istio-base@v0.3.0: packages.holos.run/network-istio@v0 supports the upstream versions from 1.30.0 to before 1.31.0, and this one has "1.31.6"
...
holos module check fails until these ranges are wider
```

The test passed, so you can widen the four ranges. The tool leaves this to you, because a
range is a promise to the people who use the package.

```shell
cd ~/shoal-upgrade/foundation
perl -pi -e 's/min: "1\.30\.0", before: "1\.31\.0"/min: "1.30.0", before: "1.32.0"/' packages/network-istio/cue.mod/module.cue
```

**Prepare the second upgrade.** The second upgrade needs a CoreDNS version that
`network-cilium` does not support. No such version exists today: `network-cilium` accepts
every chart from 1.48.0 to before 2.0.0, and the newest is 1.50.10. That range promises
more than anybody tested, since the only version that ran is 1.48.2. So make it one minor
version, as the range of Cilium is. It goes along with this release:

```shell
cd ~/shoal-upgrade/foundation
perl -pi -e 's/min: "1\.48\.0", before: "2\.0\.0"/min: "1.48.0", before: "1.49.0"/' packages/network-cilium/cue.mod/module.cue
git diff
```

The diff has two files. In `network-istio`, four versions in `deps`, and four ranges,
versions and digests below them are new. In `network-cilium`, one line changes:

```diff
-		upstream: {min: "1.48.0", before: "2.0.0"}
+		upstream: {min: "1.48.0", before: "1.49.0"}
```

`network-istio` keeps its wide range for CoreDNS. The second upgrade needs the difference.

**Check before you release.** The release job runs `holos module check`. When it finds a
problem in the content, the tag is used up. So run the same check here first:

```shell
cd ~/shoal-upgrade
rm -rf check
cp -R foundation/packages/network-istio check
cp shoal/cue.mod/holos.keys check/cue.mod/
cd check
holos module check
```

It prints a line that starts with `verified` for each of the eight packages and no line
that starts with `problem:`. The last line is:

```text
no platform to render, so the objects of the components were not compared
```

Do the same for `network-cilium`, which has five packages:

```shell
cd ~/shoal-upgrade
rm -rf check
cp -R foundation/packages/network-cilium check
cp shoal/cue.mod/holos.keys check/cue.mod/
cd check
holos module check
```

Open the pull request:

```shell
cd ~/shoal-upgrade/foundation
git commit -a -s -S -m "Raise Istio to 1.31 in network-istio" -m "The cluster test of Shoal passed with it. Also support only the minor version of CoreDNS that was tested in network-cilium."
git push -u origin HEAD
gh pr create --fill
```

Wait for the two checks. If it says that no checks are reported, run it again after a few
seconds.

```shell
gh pr checks --watch
```

When both pass, merge:

```shell
gh pr merge --merge --delete-branch
```

Release both meta-packages. Both are at v0.2.1, and `foundation-shoal` accepts them before
v0.3.0, so these are v0.2.2. Look at the last commit again before you tag it:

```shell
cd ~/shoal-upgrade/foundation
git switch main
git pull
git log --oneline -1
```

```shell
for p in network-cilium network-istio; do git tag -s $p/v0.2.2 -m "$p v0.2.2" origin/main && git push origin $p/v0.2.2; done
```

Repeat this until both tags are there, each with a green `✓`:

```shell
gh run list -w release.yml -L 2
```

### 1.5 Raise them in foundation-shoal

`foundation-shoal` is the one that Shoal uses. It has the versions that were tested
together, so this runs the cluster test again, for five to seven minutes:

```shell
cd ~/shoal-upgrade/foundation
git switch -c foundation-shoal-istio-1.31
cd packages/foundation-shoal
holos module update --site ../../../shoal network-cilium network-istio
```

It prints the six packages that it raises near the start, and `wrote the tested versions to
cue.mod/module.cue` at the end. There is no warning this time, since `foundation-shoal`
has no range of its own for Istio.

Check it as the release job will. It has eleven packages:

```shell
cd ~/shoal-upgrade
rm -rf check
cp -R foundation/packages/foundation-shoal check
cp shoal/cue.mod/holos.keys check/cue.mod/
cd check
holos module check
```

Open the pull request, and wait for its checks:

```shell
cd ~/shoal-upgrade/foundation
git commit -a -s -S -m "Raise the network packages in foundation-shoal" -m "They bring Istio 1.31. The cluster test of Shoal passed with it."
git push -u origin HEAD
gh pr create --fill
```

```shell
gh pr checks --watch
```

```shell
gh pr merge --merge --delete-branch
```

Look at the last commit, then release it as v0.2.2:

```shell
git switch main
git pull
git log --oneline -1
```

```shell
git tag -s foundation-shoal/v0.2.2 -m "foundation-shoal v0.2.2" origin/main && git push origin foundation-shoal/v0.2.2
```

Repeat this until your tag is there with a green `✓`:

```shell
gh run list -w release.yml -L 1
```

### 1.6 Take the new version into Shoal

First start the cluster that you will upgrade, from `main`, which still has Istio 1.30.
The option `-k` keeps it after its test. This takes about five minutes.

```shell
cd ~/shoal-upgrade/shoal
git switch main
git pull
test/cluster.sh -k
```

```text
 271s  PASS
 271s  kept the cluster; to use it: kind export kubeconfig --name shoal
```

```shell
kind export kubeconfig --name shoal
kubectl get deployments,daemonsets -n istio-system -o wide
```

The column `IMAGES` has `1.30.10-distroless@sha256:` and a digest in all three rows.

Now raise the version. One command brings in everything that you released:

```shell
cd ~/shoal-upgrade/shoal
git switch -c istio-1.31
cue mod get packages.holos.run/foundation-shoal@v0.2.2
git diff --stat
```

```text
 cue.mod/module.cue | 14 +++++++-------
 1 file changed, 7 insertions(+), 7 deletions(-)
```

These are `foundation-shoal`, the two network packages and Istio's four. Verify them:

```shell
holos module check
```

There are twelve lines with `verified`, one for each package, and no line with `problem:`.
Each `verified` line ends with the SHA-256 of the key that signed the package. It is
`b7556864d2726c452ed5943828d5d5b959b92cb71efbd03f85d514cfc009fba7`, the foundation's.

Render, and look at what changes in the cluster:

```shell
holos render platform
perl -pi -e 's/foundation-shoal\@v0\.2\.1/foundation-shoal\@v0.2.2/' README.md
git add -A
git diff --cached --stat
```

The second command keeps the version in Shoal's README the same as the site's.

49 files change, no file is new and none goes away. The changes in `deploy/` are in
`istio-base`, `istiod`, `istio-cni` and `ztunnel`, and in the list
`deploy/holos.manifest.json` with its checksum. A good place to start reading:

```shell
git diff --cached deploy/ztunnel deploy/istiod/apps_v1_Deployment_istio-system_istiod.yaml
```

Open the pull request:

```shell
git commit -s -S -m "Upgrade Istio to 1.31.6" -m "Istio 1.30 gets no more fixes."
git push -u origin HEAD
gh pr create --fill
```

Its check `test` verifies the signatures again, compares `deploy/` with a new render, and
runs the cluster test on a new cluster. It takes five to six minutes.

```shell
gh pr checks --watch
```

Read the change on GitHub as a reviewer would, and merge:

```shell
gh pr merge --merge --delete-branch
```

### 1.7 Apply it to the running cluster

**What it does to traffic.** On each node, the new ztunnel takes over from the old one.
In two trials, all short requests succeeded during the upgrade, 275 of 275 and 90 of 90. In a
third, 99 of 101 did. The other two were about four seconds apart, and could not resolve the
server's name. The likely cause is that the old ztunnel on that node was not ready after
`istio-cni` was replaced, so Kubernetes stopped it nine seconds before the new one started.

A connection that stays open longer than the old ztunnel does not survive. In all three
trials, the one long download broke off. So plan for it in a cluster that people use: tell
the owners of databases, streams and other long connections, and make sure that their
clients connect again. To avoid it, drain each node before its ztunnel changes, as
[Istio describes](https://istio.io/latest/docs/ambient/upgrade/helm/).

To see it yourself, start a slow download through the mesh in a second terminal. It takes
more than ten minutes, so it will still be running when ztunnel changes.

```shell
export KUBECONFIG=$HOME/shoal-upgrade/kubeconfig
kubectl exec -n test-mesh client -- curl -sS --limit-rate 300k -o /dev/null http://server.test-mesh/data/large
```

Go back to the first terminal. Apply Istio in the order that Istio asks for: the CRDs, then
the control plane, then the two parts on the nodes. Wait for each before the next.

```shell
cd ~/shoal-upgrade/shoal
git switch main
git pull
kubectl apply --server-side -f deploy/istio-base
```

```shell
kubectl apply --server-side -f deploy/istiod
kubectl rollout status -n istio-system deployment/istiod --timeout 5m
```

```shell
kubectl apply --server-side -f deploy/istio-cni
kubectl rollout status -n istio-system daemonset/istio-cni-node --timeout 5m
```

Before you change ztunnel, wait until the old one is ready on every node. Kubernetes keeps a
ready ztunnel until the new one is ready, but does not wait with one that is not ready:

```shell
kubectl rollout status -n istio-system daemonset/ztunnel --timeout 5m
```

This wait was tried once, and 74 of 74 short requests succeeded. But the old ztunnel stayed
ready all the time in that trial, so the wait ended at once. It does not show that the wait
prevents the gap.

```shell
kubectl apply --server-side -f deploy/ztunnel
kubectl rollout status -n istio-system daemonset/ztunnel --timeout 5m
```

Each object prints `serverside-applied`, and each wait ends with `successfully rolled out`.
All of it takes one to two and a half minutes. The download in the second terminal ends with:

```text
curl: (18) end of response with 177405674 bytes missing
command terminated with exit code 18
```

Then apply everything once, so that the cluster has all of `deploy/`:

```shell
for d in deploy/*/; do kubectl apply --server-side -f $d; done
```

### 1.8 See that it works

```shell
kubectl get deployments,daemonsets -n istio-system -o wide
kubectl get pods -A
```

The three images have `1.31.6-distroless@sha256:` and a digest, and every pod is `Running` and ready.

The pods of the cluster test are still there, so you can repeat its checks. A client in the
mesh gets an answer over mTLS. This prints `200`:

```shell
kubectl exec -n test-mesh client -- curl -sS --max-time 5 -o /dev/null -w '%{http_code}\n' http://server.test-mesh/data/
```

A client outside the mesh is refused. This fails, as it should, with
`Connection reset by peer` or `Empty reply from server`:

```shell
kubectl exec -n test-outside client -- curl -sS --max-time 5 http://server.test-mesh/data/
```

The first upgrade is done. Remove the cluster, since the next tests need its name:

```shell
kind delete cluster --name shoal
```

## Upgrade 2: CoreDNS past a range

`network-cilium` and `network-istio` both bring in CoreDNS, and a cluster has only one.
Here `network-istio` raises it alone. Since [step 1.4](#14-raise-them-in-network-istio),
`network-cilium` supports only charts before 1.49.0, so the check has to stop you.

Run `export CUE_REGISTRY` and `export KUBECONFIG` again if this is
[a new terminal](#in-every-new-terminal).

### 2.1 Convert and release CoreDNS

The versions here are those of the Helm chart, since the chart is what a package is made
from. Charts 1.48.2 and 1.50.10 both run CoreDNS 1.14.7, so this upgrade changes how
CoreDNS is deployed and not the program itself. For the tools that makes no difference.

1.50.10 was the newest chart on 2026-12-28. This shows if there is a newer one:

```shell
gh release list -R coredns/helm -L 3
```

Get its digest:

```shell
cd ~/shoal-upgrade/foundation
git switch main
git pull
go run ./cmd/holospkg convert -package packages/coredns -version 1.50.10
```

```text
holospkg: packages/coredns: no digest given for https://github.com/coredns/helm/releases/download/coredns-1.50.10/coredns-1.50.10.tgz: its SHA-256 is 7204e9f92f805e7b405ea04c66ce9d1aff68758fcc83a4877a58cac05403cdc5, so check it and give it
exit status 1
```

Start the conversion with this digest. For a newer chart, use its digest here and its
version in the place of 1.50.10 in all of upgrade 2. If it is 1.51 or later, the range in
[step 2.4](#24-test-it-with-network-cilium-and-widen-the-range) has to include it too.

```shell
gh workflow run convert.yml -f package=coredns -f version=1.50.10 -f sha256=7204e9f92f805e7b405ea04c66ce9d1aff68758fcc83a4877a58cac05403cdc5
```

Repeat this until the run that started just now has a green `✓`:

```shell
gh run list -w convert.yml -L 3
```

```shell
gh pr view convert/coredns-1.50.10 --web
```

Press **Approve workflows to run**, and review. The package has six objects. One is new: the
chart now gives CoreDNS a `ServiceAccount` of its own, where it used the one named
`default` before. In the `Deployment`, `initialDelaySeconds` of both probes is now 0, where
it was 60 and 30, and `terminationMessagePolicy: FallbackToLogsOnError` is new. The image
stays the same, digest included, since both charts run CoreDNS 1.14.7. When both checks are
green, merge:

```shell
gh pr merge convert/coredns-1.50.10 --merge --delete-branch
```

Look at the last commit, which must be this merge, and release the package. `coredns` is
at v0.2.1, so this is v0.3.0:

```shell
cd ~/shoal-upgrade/foundation
git switch main
git pull
git log --oneline -1
```

```shell
git tag -s coredns/v0.3.0 -m "coredns v0.3.0" origin/main && git push origin coredns/v0.3.0
```

```shell
gh run list -w release.yml -L 1
```

### 2.2 Raise it in network-istio alone

Repeat the last command until your tag is there with a green `✓`. Then test the package.
This is the cluster test again, for about five minutes.

```shell
cd ~/shoal-upgrade/foundation
git switch -c network-istio-coredns
cd packages/network-istio
holos module update --site ../../../shoal coredns
```

It passes, and already says what comes next:

```text
wrote the tested versions to cue.mod/module.cue
warning: packages.holos.run/coredns@v0.3.0: packages.holos.run/network-cilium@v0 supports the upstream versions from 1.48.0 to before 1.49.0, and this one has "1.50.10"
holos module check fails until these ranges are wider
```

The range is that of `network-cilium`, and Shoal has both. In `network-istio` nothing is
wrong. Leave the range as it is for now, and see what a site gets. Check `network-istio`:

```shell
cd ~/shoal-upgrade
rm -rf check
cp -R foundation/packages/network-istio check
cp shoal/cue.mod/holos.keys check/cue.mod/
cd check
holos module check
```

There is no line with `problem:`. Open the pull request, wait for its checks and merge:

```shell
cd ~/shoal-upgrade/foundation
git commit -a -s -S -m "Raise CoreDNS to chart 1.50.10 in network-istio" -m "The cluster test of Shoal passed with it."
git push -u origin HEAD
gh pr create --fill
```

```shell
gh pr checks --watch
```

```shell
gh pr merge --merge --delete-branch
```

Look at the last commit, and release `network-istio` v0.2.3:

```shell
git switch main
git pull
git log --oneline -1
```

```shell
git tag -s network-istio/v0.2.3 -m "network-istio v0.2.3" origin/main && git push origin network-istio/v0.2.3
```

```shell
gh run list -w release.yml -L 1
```

### 2.3 See the check refuse it

Wait for the green `✓` of your tag. Then take only the new `network-istio` into Shoal, as a
site in a hurry might:

```shell
cd ~/shoal-upgrade/shoal
git switch main
git pull
cue mod get packages.holos.run/network-istio@v0.2.3
git diff --stat
```

Two versions change: `network-istio`, and `coredns`, which it asks for.

```shell
holos module check
```

All twelve signatures are good. The check fails all the same, and names `network-cilium`:

```text
warning: packages.holos.run/coredns@v0.3.0: packages.holos.run/foundation-shoal@v0 did not test this version
warning: packages.holos.run/network-istio@v0.2.3: packages.holos.run/foundation-shoal@v0 did not test this version
problem: packages.holos.run/coredns@v0.3.0: packages.holos.run/network-cilium@v0 supports the upstream versions from 1.48.0 to before 1.49.0, and this one has "1.50.10"
error at internal/cli/module.go:95: the module check failed: problems: 1
```

Ask who wants which CoreDNS:

```shell
holos module why coredns
```

```text
packages.holos.run/coredns@v0.3.0
ASKED BY                                    MINIMUM  TESTED  RANGE
packages.holos.run/foundation-shoal@v0.2.2  v0.2.1   v0.2.1  -
packages.holos.run/network-cilium@v0.2.2    v0.2.1   v0.2.1  upstream from 1.48.0 to before 1.49.0
packages.holos.run/network-istio@v0.2.3     v0.3.0   v0.3.0  upstream from 1.48.0 to before 2.0.0
```

CUE picked v0.3.0, the highest version that a package asks for. `network-cilium` never said
that it works with it.

You can't render past the check either:

```shell
holos render platform
```

```text
error at component/v1beta1/load.go:37: packages.holos.run/coredns@v0.3.0 is not in cue.mod/holos.sum: run holos module check
packages.holos.run/network-istio@v0.2.3 is not in cue.mod/holos.sum: run holos module check
```

Undo the change. The next step tests with this directory as it is.

```shell
git restore cue.mod
git status
```

`git status` says that there is nothing to commit.

### 2.4 Test it with network-cilium, and widen the range

```shell
cd ~/shoal-upgrade/foundation
git switch -c network-cilium-coredns
cd packages/network-cilium
holos module update --site ../../../shoal coredns
```

The test passes after about five minutes, with the same warning. Now the wider range has
something behind it. Accept the minor versions up to the one that you tested:

```shell
cd ~/shoal-upgrade/foundation
perl -pi -e 's/min: "1\.48\.0", before: "1\.49\.0"/min: "1.48.0", before: "1.51.0"/' packages/network-cilium/cue.mod/module.cue
git diff
```

Three lines change: the version in `deps`, the range, and the tested version with its
digest. Check it as the release job will:

```shell
cd ~/shoal-upgrade
rm -rf check
cp -R foundation/packages/network-cilium check
cp shoal/cue.mod/holos.keys check/cue.mod/
cd check
holos module check
```

There is no line with `problem:`. Open the pull request, wait and merge:

```shell
cd ~/shoal-upgrade/foundation
git commit -a -s -S -m "Support CoreDNS chart 1.50 in network-cilium" -m "The cluster test of Shoal passed with 1.50.10."
git push -u origin HEAD
gh pr create --fill
```

```shell
gh pr checks --watch
```

```shell
gh pr merge --merge --delete-branch
```

Look at the last commit, and release `network-cilium` v0.2.3:

```shell
git switch main
git pull
git log --oneline -1
```

```shell
git tag -s network-cilium/v0.2.3 -m "network-cilium v0.2.3" origin/main && git push origin network-cilium/v0.2.3
```

```shell
gh run list -w release.yml -L 1
```

### 2.5 Raise both in foundation-shoal

Wait for the green `✓` of your tag, and then:

```shell
cd ~/shoal-upgrade/foundation
git switch -c foundation-shoal-coredns
cd packages/foundation-shoal
holos module update --site ../../../shoal network-cilium network-istio
```

It raises the two network packages and `coredns`, and ends without a warning. Check it, open
the pull request, wait and merge:

```shell
cd ~/shoal-upgrade
rm -rf check
cp -R foundation/packages/foundation-shoal check
cp shoal/cue.mod/holos.keys check/cue.mod/
cd check
holos module check
```

```shell
cd ~/shoal-upgrade/foundation
git commit -a -s -S -m "Raise CoreDNS in foundation-shoal" -m "Both network packages support chart 1.50.10 now. The cluster test of Shoal passed with it."
git push -u origin HEAD
gh pr create --fill
```

```shell
gh pr checks --watch
```

```shell
gh pr merge --merge --delete-branch
```

Look at the last commit, and release `foundation-shoal` v0.2.3:

```shell
git switch main
git pull
git log --oneline -1
```

```shell
git tag -s foundation-shoal/v0.2.3 -m "foundation-shoal v0.2.3" origin/main && git push origin foundation-shoal/v0.2.3
```

```shell
gh run list -w release.yml -L 1
```

### 2.6 Take it into Shoal and apply it

Wait for the green `✓` of your tag. Then start the old state again, from `main`. It has
Istio 1.31 and the old CoreDNS.

```shell
cd ~/shoal-upgrade/shoal
git switch main
git pull
test/cluster.sh -k
```

```shell
kind export kubeconfig --name shoal
kubectl get pods -n kube-system -l k8s-app=kube-dns
```

Raise the version. This time the check passes:

```shell
cd ~/shoal-upgrade/shoal
git switch -c coredns-1.50
cue mod get packages.holos.run/foundation-shoal@v0.2.3
holos module check
```

`why` names both network packages, and both have tested v0.3.0:

```shell
holos module why coredns
```

```text
packages.holos.run/coredns@v0.3.0
ASKED BY                                    MINIMUM  TESTED  RANGE
packages.holos.run/foundation-shoal@v0.2.3  v0.3.0   v0.3.0  -
packages.holos.run/network-cilium@v0.2.3    v0.3.0   v0.3.0  upstream from 1.48.0 to before 1.51.0
packages.holos.run/network-istio@v0.2.3     v0.3.0   v0.3.0  upstream from 1.48.0 to before 2.0.0
```

Render, and look at the change:

```shell
holos render platform
perl -pi -e 's/foundation-shoal\@v0\.2\.2/foundation-shoal\@v0.2.3/' README.md
git add -A
git diff --cached --stat
```

Eleven files change: six in `deploy/coredns`, with
`v1_ServiceAccount_kube-system_coredns.yaml` as the only new one, two in `cue.mod`, the
README, and the list of files with its checksum.

Open the pull request, wait and merge:

```shell
git commit -s -S -m "Upgrade CoreDNS to chart 1.50.10" -m "Both network packages support it now."
git push -u origin HEAD
gh pr create --fill
```

```shell
gh pr checks --watch
```

```shell
gh pr merge --merge --delete-branch
```

**What it does to DNS.** Shoal runs one replica of CoreDNS, and upstream's settings stop the
old pod before the new one is ready. With one lookup each second, two of 40 failed in one
trial, and four of 26 in another, in about four seconds. With two replicas, 45 of 45
succeeded. So in a cluster that people use, set two replicas before you upgrade, as the
[README](../README.md#a-parameter) shows.

Apply it to the running cluster:

```shell
cd ~/shoal-upgrade/shoal
git switch main
git pull
kubectl apply --server-side -f deploy/coredns
kubectl rollout status -n kube-system deployment/coredns --timeout 5m
```

The events can have a `FailedCreate` with `serviceaccount "coredns" not found`. The first try
to make the pod can come before the new `ServiceAccount`. Kubernetes tries again by itself,
and nothing is left to do.

```shell
for d in deploy/*/; do kubectl apply --server-side -f $d; done
```

There is one CoreDNS, from the new chart:

```shell
kubectl get deployment -n kube-system coredns -L helm.sh/chart
```

```text
NAME      READY   UP-TO-DATE   AVAILABLE   AGE     CHART
coredns   1/1     1            1           7m16s   coredns-1.50.10
```

It answers a pod. This prints `10.96.0.1`:

```shell
kubectl exec -n test-outside client -- dig +short +time=2 +tries=1 kubernetes.default.svc.cluster.local
```

Both upgrades are done. Remove the cluster:

```shell
kind delete cluster --name shoal
```

Shoal needs nothing of `~/shoal-upgrade` any more, so you can remove that directory too.

## When a step fails

| What you see | What it means | What to do |
| --- | --- | --- |
| The checks of a conversion pull request don't start | GitHub holds them | Press **Approve workflows to run** on the pull request. |
| `convert` fails with `make the branch ..., which must not exist` | An earlier run made it | Close the earlier pull request, delete its branch on GitHub, and start the job again. |
| `convert` fails with `has SHA-256 ..., want ...` | The digest is wrong, or upstream changed the file | Compare with step 1.1 or 2.1. If the file changed under the same version, stop and find out why. |
| `convert` fails with `ask for the digest of the image ...` | The registry did not answer, or does not have the image yet | Start the job again after some minutes. |
| `convert` refuses the new version for another reason | The chart changed in a way that the package can't follow | The message says what. [Convert an upstream chart](https://github.com/holos-run/foundation#convert-an-upstream-chart-or-manifest) describes `package.yaml`. |
| `kind cluster shoal exists already` | A cluster is left over | `kind delete cluster --name shoal`, and run the step again. |
| `holos module update` fails | The render or the cluster test failed | It wrote nothing and removed its cluster. The output has the pods and the events. Run it again if the cause was the network. Otherwise the new version does not work with the others, so don't raise it. |
| `holos module update` finds no newer version | The release is not done, or failed | Look at `gh run list -w release.yml`. |
| `cue mod get` says `module not found` | The same | The same. |
| `holos module check` has a `problem:` line | It names the package and the reason | In a clone of `shoal`, `git restore cue.mod` takes you back. Nothing was rendered or applied. |
| `holos module check` or `holos render platform` says `has changed content` | CUE's cache on your computer has another build of the same version, such as one from a trial | Run `export CUE_CACHE_DIR=$(mktemp -d)`, which gives CUE an empty cache in this terminal, and then the step again. If the message comes back, stop and find out why. |
| The check `test` in Shoal fails on `deploy` | `deploy/` is not what the site renders | Run `holos render platform`, commit `deploy/` and push. |

**A release that fails.** These commands take the newest failed one, so repeat them if
several failed. Read why first:

```shell
cd ~/shoal-upgrade/foundation
gh run view $(gh run list -w release.yml --status failure -L 1 --json databaseId --jq '.[0].databaseId') --log-failed
```

If the reason was a passing one, such as the network, run the failed job again. That is
safe, since a release never replaces a version that is there:

```shell
gh run rerun $(gh run list -w release.yml --status failure -L 1 --json databaseId --jq '.[0].databaseId') --failed
```

If the content was wrong, fix it in a pull request and release it with the **next**
version, such as v0.2.3 in the place of v0.2.2. A tag can't be moved or deleted, so the
failed version stays unused. The later commands of this page then need the higher number.

## How to go back

**Before you merge,** close the pull request and delete the branch. Nothing happened yet.

**A released package** stays. Nobody can take back a tag or a version, and no site gets it
unless it asks for it. If one is bad, release a fixed one as the next version.

**Shoal** goes back with a revert of the pull request that raised the version. The old
packages are still there and still signed. Right after the merge, its commit is the last
one on `main`:

```shell
cd ~/shoal-upgrade/shoal
git switch main
git pull
git switch -c go-back
git revert --no-edit -s -S -m 1 HEAD
holos module check
holos render platform
git status
```

`git status` shows no change, since the revert has the old render too. Open a pull request
and merge it as before. If a cluster runs with the new version, apply it there, for Istio
in the reverse order: the
nodes' parts first, and the control plane after them.

```shell
git switch main
git pull
kubectl apply --server-side -f deploy/ztunnel
kubectl rollout status -n istio-system daemonset/ztunnel --timeout 5m
```

```shell
kubectl apply --server-side -f deploy/istio-cni
kubectl rollout status -n istio-system daemonset/istio-cni-node --timeout 5m
```

```shell
kubectl apply --server-side -f deploy/istiod
kubectl rollout status -n istio-system deployment/istiod --timeout 5m
```

```shell
for d in deploy/*/; do kubectl apply --server-side -f $d; done
```

This was tried once, from 1.31.6 back to 1.30.10, minutes after the upgrade. All 75 short
requests during it succeeded, and long connections break as on the way up. Istio's
documentation does not promise it. If you use a new field of the 1.31 CRDs, going back
loses it.

Going back from the CoreDNS upgrade was tried too, with `kubectl apply --server-side -f
deploy/coredns`. `kubectl apply` removes nothing, so the new `ServiceAccount` named
`coredns` stays. Nothing uses it, and you can delete it:

```shell
kubectl delete serviceaccount -n kube-system coredns
```

## Later upgrades

Nobody has tried these yet. This is the order that the versions suggest. Each is the same
walk as upgrade 1, one minor version at a time, with a wider range in the meta-packages
where the check asks for it.

1. **cert-manager 1.21 and Cilium 1.19,** in any order, each in its own pull requests.
   cert-manager 1.21 supports Kubernetes 1.33, which Shoal has. Cilium 1.19 changes some
   defaults and removes old fields, so read its
   [upgrade guide](https://docs.cilium.io/en/v1.19/operations/upgrade/) first.
2. **Kubernetes 1.34.** This is not a package. It is the image of the nodes in
   `test/kind.yaml`, and `kubeVersion` in each `package.yaml` of `foundation` that has one.
   After it comes **cert-manager 1.22,** which needs
   [Kubernetes 1.34 or later](https://cert-manager.io/docs/releases/).
3. **Gateway API 1.6.** Shoal has 1.5.1. Cilium 1.20
   [supports 1.6.3](https://docs.cilium.io/en/v1.20/network/servicemesh/gateway-api/gateway-api/),
   and Istio 1.32 [lists 1.6.1](https://istio.io/latest/docs/releases/supported-releases/).
4. **Cilium 1.20 and Istio 1.32,** after the new Gateway API.

Istio 1.30, cert-manager 1.20 and Kubernetes 1.33 get no more fixes from their projects, and
neither does Kubernetes 1.34. So don't stop there.
