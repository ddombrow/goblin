; What `space s` lists without a language server; see c.names.scm. goblin's own.
(module (expression_statement (assignment left: (identifier) @variable)))
(class_definition name: (identifier) @class)
(function_definition name: (identifier) @function)
(class_definition body: (block (function_definition name: (identifier) @method)))
(class_definition body: (block (decorated_definition (function_definition name: (identifier) @method))))
