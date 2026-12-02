///|
test "version prints the contract version" {
  inspect(@contracts.version(), content="0.3.0")
}
