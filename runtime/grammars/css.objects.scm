; From Helix's runtime/queries. Licensed under the MPL-2.0.
; Rule sets and their declaration blocks
(rule_set) @function.around
(rule_set
  (block) @function.inside)

(keyframe_block_list) @function.around
(keyframe_block
  (block) @function.inside)

; At-rules with a body (e.g. @media, @supports)
(media_statement) @class.around
(media_statement
  (block) @class.inside)

; Declarations as key/value entries
(declaration) @entry.around
(declaration
  ":"
  (_) @entry.inside)

(comment) @comment.inside
(comment)+ @comment.around

; goblin's own, from tools/grammars. `@text` is where brackets aren't code, and `@code` where they are again.
[(string_value) (comment)] @text
