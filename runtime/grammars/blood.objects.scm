; goblin's own, from tools/grammars. `@text` is where brackets aren't code, and `@code` where they are again.
(fn_item) @function.around
(fn_item body: (_) @function.inside)

(closure body: (_) @function.inside) @function.around

(struct_item "{" @class.inside "}" @class.inside) @class.around
(enum_item "{" @class.inside "}" @class.inside) @class.around
(trait_item "{" @class.inside "}" @class.inside) @class.around
(service_item "{" @class.inside "}" @class.inside) @class.around
(impl_item "{" @class.inside "}" @class.inside) @class.around
(type_item) @class.around

(parameters
  ((_) @parameter.inside . ","? @parameter.around) @parameter.around)

(type_parameters
  ((_) @parameter.inside . ","? @parameter.around) @parameter.around)

(closure
  ((closure_parameter) @parameter.inside . ","? @parameter.around) @parameter.around)

(call_expr
  ((argument) @parameter.inside . ","? @parameter.around) @parameter.around)

(generic_call_expr
  ((argument) @parameter.inside . ","? @parameter.around) @parameter.around)

[(line_comment) (doc_comment)] @comment.inside

[(line_comment) (doc_comment)]+ @comment.around

(test_item body: (_) @test.inside) @test.around

(variant) @entry.around
(list_expr (_) @entry.around)
(construct_expr (field_initializer (_) @entry.inside) @entry.around)

[(string) (raw_string) (block_string) (bytes_string) (c_string) (char) (line_comment) (doc_comment)] @text
(interpolation_expression) @code
