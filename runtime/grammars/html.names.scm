; What `space s` lists without a language server; see c.names.scm. goblin's own.
((element . (start_tag (tag_name) @_tag) . (text) @section)
  (#any-of? @_tag "h1" "h2" "h3" "h4" "h5" "h6" "title"))
((attribute (attribute_name) @_name [(attribute_value) @id (quoted_attribute_value (attribute_value) @id)])
  (#eq? @_name "id"))
