# Shoal

A small local Kubernetes cluster that is built only from the signed CUE module
packages of [holos-run/foundation](https://github.com/holos-run/foundation). It
is the first proof of that package format, and its scope is the networking layer:
Cilium and Istio, with the CoreDNS, Gateway API and cert-manager that they share.

It is also an example to copy. The whole site is a version, a trusted key, two values
and a [policy](#policy) of one rule, and it has no component of its own. `deploy/`
holds the rendered manifests, one file for each Kubernetes object, so an upgrade shows
as a diff in a pull request.

## Render

You need:

- [CUE](https://cuelang.org/docs/introduction/installation/) v0.17.1 or later
- `holos` v0.110.0 or later. Download it from its
  [releases](https://github.com/holos-run/holos/releases), or install it with
  [Homebrew](https://brew.sh):

  ```shell
  brew install holos-run/tap/holos
  ```

  `holos --version` prints the version.

Then, in a clone of this repository:

1. Tell CUE where the packages are. They are public and need no login.

   ```shell
   export CUE_REGISTRY=packages.holos.run=quay.io/holos-run
   ```

2. Get the package. It brings in the others.

   ```shell
   cue mod get packages.holos.run/foundation-shoal@v0.6.0
   ```

3. Check the versions, the digests and the signatures. This writes what it verified
   to `cue.mod/holos.sum`, and the render refuses anything else.

   ```shell
   holos module check
   ```

4. Render the platform into `deploy/`.

   ```shell
   holos render platform
   ```

In an unchanged clone, `git status` shows no change after these steps.

## Upgrade

See which packages have a newer version, with the upstream version that each holds:

```shell
holos module outdated
```

Then do the four steps again with the newer version of `foundation-shoal`, whose
packages were tested together. You can also raise one package alone, such as
`packages.holos.run/coredns`. `outdated` says whether every meta-package supports
that version, and `holos module check` fails when one does not. To see which ones ask
for a package, and the versions that they support:

```shell
holos module why coredns
```

[Two upgrades, step by step](docs/upgrade-walkthrough.md) takes a new version of Istio and
one of CoreDNS all the way, from the upstream chart to a running cluster.

## Customize

A site never edits a package. It sets what it needs beside it, in CUE. All `.cue`
files in the top directory count as one, so each example here is a new file, and to
undo it you remove the file and render again. You can also write it into
`components.cue`.

After each change, check it and render. `git diff --stat` then shows what changed:

```shell
cue vet -c=false ./...
holos render platform
git diff --stat
```

### A parameter

Images, requests, limits, replicas, node selectors and tolerations are parameters.
Run two replicas of CoreDNS with `coredns.cue`:

```cue
package holos

_foundation: config: components: coredns: config: workloads: "apps/v1/Deployment": "kube-system/coredns": replicas: 2
```

Two keys select an object: its API version and kind, and its namespace and name. One
line of `deploy/coredns/apps_v1_Deployment_kube-system_coredns.yaml` changes. So do
`deploy/holos.manifest.json`, the list that holos keeps of its files, and its
checksum, `deploy/holos.manifest.json.sha256`. The
[`#Config`](https://github.com/holos-run/foundation/blob/main/packages/coredns/component.gen.cue)
of a package lists its parameters.

### A patch

For what has no parameter, use a strategic merge patch, with the same two keys. Give
CoreDNS more time to stop with `coredns-patch.cue`:

```cue
package holos

_foundation: config: components: coredns: {
	patches: "apps/v1/Deployment": "kube-system/coredns": spec: template: spec: terminationGracePeriodSeconds: 60
}
```

A patch runs Kustomize, and each object keeps its own file. The first patch of a
component also changes the indentation of all its files once, so
`git diff --ignore-all-space` shows little more than your change.

Every package works this way, since they all have the
[shared shape](https://github.com/holos-run/foundation#the-shared-shape). The kind alone,
such as `patches: Deployment`, is no key, and stops the render.

`cue vet` and the render refuse a parameter, an object or a container that the
package does not have. A patch can add a container by giving it an `image`. They do
not know the fields of Kubernetes, so a misspelled field inside a patch fails only
when you apply it.

### Undo

```shell
rm coredns.cue coredns-patch.cue
holos render platform
git status
```

## Policy

A policy has the last word on every file in `deploy/`, whichever package made it. Holos
unifies it with each object after the patches. When it refuses one, the render stops and
writes nothing.

`policy.cue` has the policy of this site. Its one rule is that each container of a
Deployment, a DaemonSet or a StatefulSet names its image by digest. Every package does
that already, so the rule changes no file. It is there for what a site changes itself.

To see it refuse an image, take the digest away with `image.cue`:

```cue
package holos

_foundation: config: components: coredns: {
	patches: "apps/v1/Deployment": "kube-system/coredns": spec: template: spec: containers: [{
		name:  "coredns"
		image: "coredns/coredns:1.14.7"
	}]
}
```

`holos render platform` then stops with this error, and `git status` shows no change
in `deploy/`:

```
the policy stops the render, so no artifact was written:
component coredns: coredns/apps_v1_Deployment_kube-system_coredns.yaml: apps/v1/Deployment kube-system/coredns: spec.template.spec.containers.0.image: pin the image by digest:
    ./policy.cue:13:22
    ./policy.cue:13:50
```

Remove `image.cue` again.

To add a rule, write it in `policy.cue` under the same two keys as a patch, but always in
brackets. This one gives every object a label:

```cue
_policy: object: [_]: [_]: metadata: labels: "example.com/team": *"platform" | string
```

Then render, and read the change with `git diff -w`, since a rule that adds a field also
changes the indentation of the file. It wraps the long lines too, which `-w` still
shows. Try each rule on an object that it must refuse: nothing reports a misspelled
field in a rule that selects no object.

Two lines put the policy to work, once for all components and not in each package:

- `holos: spec: policy: _policy` in `component/component.cue` gives it to each component.
- `policyMode: "Required"` in `platform/platform.cue` stops the render when a component
  has no policy.

The foundation's README says [what a rule can do](https://github.com/holos-run/foundation#policy)
and when to use another field.

## Make it your own

1. Copy the repository, and give it your module path in `cue.mod/module.cue` and
   your platform's name in `platform/platform.cue`.
2. In `components.cue`, set the name of your cluster and the address where a node
   reaches its API server. Keep the rule in `policy.cue`, or write your own.
3. `cue.mod/holos.keys` says whom you trust. Compare the last column of
   `cue.mod/holos.sum` with the SHA-256 of the foundation's key on
   [holos.run](https://holos.run/security/#foundation-packages).
4. Do the [four steps](#render), and commit `cue.mod/` and `deploy/`.

The cluster has to come without a CNI, kube-proxy and CoreDNS, as in
`test/kind.yaml`. Put the steps of `.github/workflows/test.yml` in your own checks,
so that nobody can merge an unsigned package or an old render.

## Test

```shell
test/cluster.sh
```

The script makes a kind cluster of two nodes named `shoal`, applies `deploy/`,
tests it and removes the cluster, in about five minutes. It needs Docker,
[kind](https://kind.sigs.k8s.io) and kubectl. It leaves your kubeconfig alone, and
stops when a kind cluster named `shoal` exists already. Every pull request runs it
on GitHub too, after a check that `deploy/` is what the site renders.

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
| `components.cue` | the package that the site uses, and the values that it gives |
| `policy.cue` | the rules that every rendered object must pass |
| `cue.mod/module.cue` | the version of each package, written by `cue mod get` |
| `cue.mod/holos.keys` | the foundation's public key |
| `cue.mod/holos.sum` | what `holos module check` verified |
| `platform/`, `component/` | what `holos render platform` loads, the same for every site |
| `deploy/` | what it renders. Never edit it by hand |
| `test/` | the kind cluster, the script and its test pods |
| `docs/` | the walkthrough of two upgrades |

## License

[Apache-2.0](LICENSE)
