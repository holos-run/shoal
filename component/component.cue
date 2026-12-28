package holos

import "encoding/json"

// holos sets these tags for each component.
_name:         string @tag(holos_component_name)
_path:         string @tag(holos_component_path)
_buildContext: string @tag(holos_build_context)

// Only a component with patches and slice: true uses the build context.
_foundation: buildContext: json.Unmarshal(_buildContext)

holos: _components[_name]
