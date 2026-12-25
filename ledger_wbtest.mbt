///|
test "empty ledger has no lots" {
  let ledger = Ledger::new()
  assert_eq(ledger.count(), 0)
}

///|
test "grant rejects empty identifiers and nonpositive units" {
  let ledger = Ledger::new()
  assert_true(ledger.grant("", 2, None) is Err(InvalidId))
  assert_true(ledger.grant("x", 0, None) is Err(InvalidQuantity))
  assert_true(ledger.grant("x", -1, None) is Err(InvalidQuantity))
  assert_eq(ledger.count(), 0)
}

///|
test "a duplicate grant does not alter existing lots" {
  let ledger = Ledger::new()
  assert_true(ledger.grant("lesson-pack", 10, Some(30)) is Ok(_))
  assert_true(ledger.grant("lesson-pack", 5, None) is Err(DuplicateId))
  assert_eq(ledger.count(), 1)
}
