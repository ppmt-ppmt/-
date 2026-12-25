///|
test "public API provides complete grant-use-reverse flow" {
  let l = @lesson-credit-ledger.Ledger::new()
  assert_true(l.grant("pack", 10, None) is Ok(_))
  assert_true(l.consume("session", 4, 0) is Ok(_))
  assert_true(l.balance(0) is Ok(6))
  assert_true(l.reverse("rollback", "session", 1) is Ok(_))
  assert_true(l.balance(1) is Ok(10))
}
