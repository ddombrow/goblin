; From Helix's runtime/queries. Licensed under the MPL-2.0.
; See runtime/queries/ecma/README.md for more info.

; See runtime/queries/ecma/README.md for more info.

(jsx_self_closing_element) @xml-element.around @xml-element.inside

(jsx_element (jsx_opening_element) (_)* @xml-element.inside (jsx_closing_element))

(jsx_element) @xml-element.around

[
  (interface_declaration 
    body:(_) @class.inside)
  (type_alias_declaration 
    value: (_) @class.inside)
] @class.around

(enum_body
  (_) @entry.around)

(enum_assignment (_) @entry.inside)


(function_declaration
  body: (_) @function.inside) @function.around

(function_expression
  body: (_) @function.inside) @function.around

(arrow_function
  body: (_) @function.inside) @function.around

(method_definition
  body: (_) @function.inside) @function.around

(generator_function_declaration
  body: (_) @function.inside) @function.around

(class_declaration
  body: (class_body) @class.inside) @class.around

(class
  (class_body) @class.inside) @class.around

(export_statement
  declaration: [
    (function_declaration) @function.around
    (class_declaration) @class.around 
  ])

(formal_parameters
  ((_) @parameter.inside . ","? @parameter.around) @parameter.around)

(arguments
  ((_) @parameter.inside . ","? @parameter.around) @parameter.around)

(comment) @comment.inside

(comment)+ @comment.around

(array 
  (_) @entry.around)

(pair
  (_) @entry.inside) @entry.around

(pair_pattern
  (_) @entry.inside) @entry.around

; goblin's own, from tools/grammars. `@text` is where brackets aren't code, and `@code` where they are again.
[(string) (template_string) (template_literal_type) (regex) (jsx_text) (comment)] @text
[(template_substitution) (template_type)] @code
