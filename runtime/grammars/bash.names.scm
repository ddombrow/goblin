; What `space s` lists without a language server; see c.names.scm. goblin's own.
(function_definition name: (word) @function)
; Variables that aren't set for one command or inside something.
(program (variable_assignment name: (variable_name) @variable))
(program (declaration_command (variable_assignment name: (variable_name) @variable)))
