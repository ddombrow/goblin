; From Helix's runtime/queries. Licensed under the MPL-2.0.
(function_definition
  body: (_) @function.inside) @function.around

(command
  argument: (_) @parameter.inside)

(comment) @comment.inside

(comment)+ @comment.around

(array
  (_) @entry.around)

; goblin's own, from tools/grammars. `@text` is where brackets aren't code, and `@code` where they are again.
[(string) (raw_string) (ansi_c_string) (heredoc_body) (regex) (comment)] @text
[(command_substitution) (expansion) (process_substitution)] @code
