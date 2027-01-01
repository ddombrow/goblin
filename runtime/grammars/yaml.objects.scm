; From Helix's runtime/queries. Licensed under the MPL-2.0.
(comment) @comment.inside

(comment)+ @comment.around

(block_mapping_pair
  (_) @entry.inside) @entry.around


; goblin's own, from tools/grammars. `@text` is where brackets aren't code, and `@code` where they are again.
[(double_quote_scalar) (single_quote_scalar) (block_scalar) (plain_scalar) (comment)] @text
