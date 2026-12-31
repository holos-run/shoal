package holos

// _policy has the last word on every file that the site renders, whichever package made
// it. component/component.cue gives it to each component.
_policy: object: {
	// Pin the images of each workload.
	[=~"^apps/v1/(Deployment|DaemonSet|StatefulSet)$"]: [_]: spec: template: spec: {
		containers:      _pinned
		initContainers?: _pinned
	}
}

_pinned: [...{image: =~"@sha256:[0-9a-f]{64}$" | error("pin the image by digest"), ...}]
