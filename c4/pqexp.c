// pqexp.c -- libpq's exported encoding names. libpq.so exports them from libpgcommon's
// shared-library build; C4's programs link libpq and libpgcommon statically, where both
// copies would clash, so these wrap the frontend library's _private names instead.
const char *pg_encoding_to_char_private(int encoding);
int pg_char_to_encoding_private(const char *name);
int pg_valid_server_encoding_id_private(int encoding);
const char *pg_encoding_to_char(int encoding) { return pg_encoding_to_char_private(encoding); }
int pg_char_to_encoding(const char *name) { return pg_char_to_encoding_private(name); }
int pg_valid_server_encoding_id(int encoding) { return pg_valid_server_encoding_id_private(encoding); }
