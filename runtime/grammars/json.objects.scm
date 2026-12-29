; From Helix's runtime/queries. Licensed under the MPL-2.0.
(pair 
  (_) @entry.inside) @entry.around

(array
  (_) @entry.around)

(comment) @comment.inside
(comment)+ @comment.around

; goblin's own, from tools/grammars. `@text` is where brackets aren't code, and `@code` where they are again.
[(string) (comment)] @text
