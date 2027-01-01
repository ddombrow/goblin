; From Helix's runtime/queries. Licensed under the MPL-2.0.
(script_element (start_tag) (_) @xml-element.inside (end_tag))  @xml-element.around

(style_element (start_tag) (_) @xml-element.inside (end_tag)) @xml-element.around

(element (start_tag) (_)* @xml-element.inside (end_tag))

(element) @xml-element.around

(comment) @comment.around

; goblin's own, from tools/grammars. `@text` is where brackets aren't code, and `@code` where they are again.
[(text) (raw_text) (quoted_attribute_value) (comment)] @text
