; From Helix's runtime/queries. Licensed under the MPL-2.0.
((comment) @injection.content
 (#set! injection.language "comment"))

((script_element
  (raw_text) @injection.content)
 (#set! injection.language "javascript"))

((style_element
  (raw_text) @injection.content)
 (#set! injection.language "css"))

; e.g. `<input pattern="[Bb]anana|[Cc]herry" />
(attribute
  (attribute_name) @_attr (#eq? @_attr "pattern")
  (quoted_attribute_value
    (attribute_value) @injection.content)
  (#set! injection.language "regex"))
