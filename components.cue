package holos

import (
	"packages.holos.run/cert-manager/crds"
	"packages.holos.run/cert-manager:cert_manager"
	"packages.holos.run/cilium"
	"packages.holos.run/cluster-ca:cluster_ca"
	"packages.holos.run/coredns"
	"packages.holos.run/gateway-api:gateway_api"
	"packages.holos.run/istio-base:istio_base"
	"packages.holos.run/istio-cni:istio_cni"
	"packages.holos.run/istiod"
	"packages.holos.run/ztunnel"
)

// _components has each component of the cluster, by name.
_components: {
	"cert-manager":      cert_manager.#Component
	"cert-manager-crds": crds.#Component
	"cilium": cilium.#Component & {
		config: values: {
			cluster: name: "shoal"
			// Where a node reaches the API server without kube-proxy. kind gives the
			// control plane node this name, from the cluster's name in test/kind.yaml.
			k8sServiceHost: "shoal-control-plane"
		}
	}
	"cluster-ca":  cluster_ca.#Component
	"coredns":     coredns.#Component
	"gateway-api": gateway_api.#Component
	"istio-base":  istio_base.#Component
	"istio-cni":   istio_cni.#Component
	"istiod":      istiod.#Component
	"ztunnel":     ztunnel.#Component
}
