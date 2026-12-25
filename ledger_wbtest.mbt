///|
test "empty ledger has no lots" {
  let ledger = Ledger::new()
  assert_eq(ledger.count(), 0)
}
