package holos

// holos sets these tags for each component. A package needs only the name.
_name:         string @tag(holos_component_name)
_path:         string @tag(holos_component_path)
_buildContext: string @tag(holos_build_context)

holos: _components[_name].taskSet
