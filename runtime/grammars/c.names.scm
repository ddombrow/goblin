; What `space s` lists without a language server. Each capture is a name, called after what it's the name of. goblin's own.
; `@item` is for a name in several parts: those in the same one belong together. What's in a
; `@skip` isn't listed.
(preproc_def name: (identifier) @constant)
(preproc_function_def name: (identifier) @macro)
(function_declarator declarator: (identifier) @function)
(struct_specifier name: (type_identifier) @struct body: (_))
(union_specifier name: (type_identifier) @union body: (_))
(enum_specifier name: (type_identifier) @enum body: (_))
(type_definition declarator: (type_identifier) @type)
(type_definition declarator: (pointer_declarator declarator: (type_identifier) @type))
(type_definition declarator: (function_declarator declarator: (type_identifier) @type))
(type_definition declarator: (function_declarator declarator: (parenthesized_declarator (pointer_declarator declarator: (type_identifier) @type))))
; A parameter that's a function.
(parameter_declaration) @skip
