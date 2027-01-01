; What `space s` lists without a language server; see c.names.scm. goblin's own.
(function_declaration name: (identifier) @function)
(generator_function_declaration name: (identifier) @function)
(class_declaration name: (_) @class)
(method_definition name: (_) @method)
(variable_declarator name: (identifier) @function value: [(arrow_function) (function_expression)])
(assignment_expression left: (identifier) @function right: [(arrow_function) (function_expression)])
(assignment_expression left: (member_expression property: (property_identifier) @function) right: [(arrow_function) (function_expression)])
(pair key: (property_identifier) @function value: [(arrow_function) (function_expression)])
