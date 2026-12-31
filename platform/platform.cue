package holos

holos: {
	apiVersion: "v1beta1"
	kind:       "Platform"
	metadata: name: "shoal"
	// Every component renders from the same directory, which finds it by its name.
	spec: components: {
		for name, _ in _components {
			(name): {
				"name": name
				path:   "component"
				// Stops the render of a component without a policy.
				policyMode: "Required"
			}
		}
	}
}
