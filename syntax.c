/* Parses one file with tree-sitter and lays its tree out as a flat array, so that Blood holds no
 * tree-sitter pointers. */
#include <stddef.h>
#include <stdint.h>
#include <tree_sitter/api.h>

const TSLanguage *tree_sitter_typescript(void);
const TSLanguage *tree_sitter_tsx(void);
const TSLanguage *tree_sitter_c_sharp(void);

static const TSLanguage *language(uint32_t which) {
  return which == 0 ? tree_sitter_typescript() : which == 1 ? tree_sitter_tsx() : tree_sitter_c_sharp();
}

/* Matches `Node` in syntax.blood. A node's children follow it; `next` is the node after its last. */
typedef struct { uint32_t kind, field, start, end, line, last_line, next, leaf; } Row;

uint32_t warmfront_kind(uint32_t which, const char *name, size_t len, uint32_t named) {
  return ts_language_symbol_for_name(language(which), name, (uint32_t)len, named != 0);
}

uint32_t warmfront_field(uint32_t which, const char *name, size_t len) {
  return ts_language_field_id_for_name(language(which), name, (uint32_t)len);
}

/* Fills `rows` in reading order and returns how many nodes there are, which may be more than fit.
 * 0 means the file could not be parsed. */
size_t warmfront_parse(uint32_t which, const char *text, size_t len, Row *rows, size_t cap) {
  if (len > UINT32_MAX) return 0;
  TSParser *parser = ts_parser_new();
  if (!parser) return 0;
  TSTree *tree = ts_parser_set_language(parser, language(which)) ? ts_parser_parse_string(parser, NULL, text, (uint32_t)len) : NULL;
  size_t n = 0;
  if (tree) {
    TSTreeCursor at = ts_tree_cursor_new(ts_tree_root_node(tree));
    /* `next` of an open node holds its parent until the node closes */
    size_t parent = SIZE_MAX;
    for (;;) {
      TSNode node = ts_tree_cursor_current_node(&at);
      size_t here = n++;
      int fits = here < cap;
      if (fits) {
        rows[here] = (Row){ts_node_symbol(node), ts_tree_cursor_current_field_id(&at), ts_node_start_byte(node), ts_node_end_byte(node),
                           ts_node_start_point(node).row + 1, ts_node_end_point(node).row + 1, (uint32_t)parent, 0};
      }
      if (ts_tree_cursor_goto_first_child(&at)) { parent = here; continue; }
      if (fits) { rows[here].next = (uint32_t)n; rows[here].leaf = 1; }
      int done = 0;
      while (!ts_tree_cursor_goto_next_sibling(&at)) {
        if (!ts_tree_cursor_goto_parent(&at)) { done = 1; break; }
        if (n <= cap) {
          size_t closed = parent;
          parent = rows[closed].next;
          if (parent == UINT32_MAX) parent = SIZE_MAX;
          rows[closed].next = (uint32_t)n;
        }
      }
      if (done) break;
    }
    ts_tree_cursor_delete(&at);
    ts_tree_delete(tree);
  }
  ts_parser_delete(parser);
  return n;
}
