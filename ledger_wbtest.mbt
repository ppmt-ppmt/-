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

///|
test "balance excludes expired lots on their expiry day" {
  let ledger = Ledger::new()
  assert_true(ledger.grant("a", 3, Some(10)) is Ok(_))
  assert_true(ledger.grant("b", 2, None) is Ok(_))
  assert_true(ledger.balance(9) is Ok(5))
  assert_true(ledger.balance(10) is Ok(2))
  assert_true(ledger.balance(-1) is Err(InvalidDay))
}

///|
test "grant rejects invalid expiry and aggregate overflow" {
  let ledger = Ledger::new()
  assert_true(ledger.grant("bad", 1, Some(-1)) is Err(InvalidDay))
  assert_true(ledger.grant("large", 2147483647, None) is Ok(_))
  assert_true(ledger.grant("overflow", 1, None) is Err(Overflow))
  assert_true(ledger.balance(0) is Ok(2147483647))
}

///|
test "consume reduces balance and lists allocations" {
  let ledger = Ledger::new()
  assert_true(ledger.grant("a", 4, None) is Ok(_))
  match ledger.consume("visit", 2, 1) {
    Ok(parts) => {
      assert_eq(parts.length(), 1)
      assert_eq(parts[0].lot_id, "a")
      assert_eq(parts[0].units, 2)
    }
    Err(_) => fail("expected allocation")
  }
  assert_true(ledger.balance(1) is Ok(2))
}

///|
test "insufficient consume is atomic across lots" {
  let ledger = Ledger::new()
  assert_true(ledger.grant("a", 2, None) is Ok(_))
  assert_true(ledger.grant("b", 3, None) is Ok(_))
  assert_true(ledger.consume("too-much", 6, 0) is Err(InsufficientCredit))
  assert_true(ledger.balance(0) is Ok(5))
}
