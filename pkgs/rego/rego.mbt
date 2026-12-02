///|
/// Parses a strict Rego v1 module into a lossless, error-recovering CST and
/// any syntax diagnostics.
pub fn parse_module_cst(source : String) -> @syntax.ParseResult {
  @syntax.parse_module_cst(source)
}

///|
/// Parses a standalone Rego v1 query into a lossless, error-recovering CST and
/// any syntax diagnostics.
pub fn parse_query_cst(source : String) -> @syntax.ParseResult {
  @syntax.parse_query_cst(source)
}

///|
/// Parses and lowers a strict Rego v1 module into an immutable AST.
pub fn parse_module(source : String) -> @ast.Module raise @ast.LowerError {
  @ast.lower_module(@syntax.parse_module_cst(source))
}

///|
/// Parses and lowers a standalone Rego v1 query into an immutable AST.
pub fn parse_query(source : String) -> @ast.Query raise @ast.LowerError {
  @ast.lower_query(@syntax.parse_query_cst(source))
}
