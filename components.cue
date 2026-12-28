package holos

import "packages.holos.run/foundation-shoal:foundation_shoal"

// foundation-shoal has every component of the cluster. These are the few values that
// only this site knows.
_foundation: foundation_shoal.#MetaPackage & {
	config: components: cilium: config: values: {
		cluster: name: "shoal"
		// Where a node reaches the API server without kube-proxy. kind gives the
		// control plane node this name, from the cluster's name in test/kind.yaml.
		k8sServiceHost: "shoal-control-plane"
	}
}

// _components has the TaskSet of each component, by name.
_components: _foundation.taskSets
