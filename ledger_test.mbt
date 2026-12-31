///|
test "public API provides complete grant-use-reverse flow" {
  let l = @lesson-credit-ledger.Ledger::new()
  assert_true(l.grant("pack", 10, None) is Ok(_))
  assert_true(l.consume("session", 4, 0) is Ok(_))
  assert_true(l.balance(0) is Ok(6))
  assert_true(l.reverse("rollback", "session", 1) is Ok(_))
  assert_true(l.balance(1) is Ok(10))
}

///|
test "external package can query public report and forecast types" {
  let l = @lesson-credit-ledger.Ledger::new()
  assert_true(l.grant_at("package", 8, Some(4), 0) is Ok(_))
  assert_true(l.consume("class", 2, 1) is Ok(_))
  let report = match l.statement(0, 4) {
    Ok(report) => report
    Err(_) => fail("report")
  }
  assert_eq(report.expired, 6L)
  assert_eq(report.closing, 0)
  let schedule = match l.expiry_schedule(1) {
    Ok(schedule) => schedule
    Err(_) => fail("schedule")
  }
  assert_eq(schedule[0].units, 6)
  assert_eq(schedule[0].remaining_after, 0)
}
