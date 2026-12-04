package demo

# The budget of the module is smaller than this evaluation needs.
long := count([1 | some x in numbers.range(1, 2000); x > 0])

ok := "ok"

# OPA compares the bytes of UTF-8. The engine compares the units of UTF-16.
order := sort(["\uffee", "😀"])

# The module of OPA asks its host for this builtin, and no SDK has it.
hex_code := hex.encode("az")
