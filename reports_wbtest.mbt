///|
test "historical snapshot is independent and ignores later changes" {
  let l = Ledger::new()
  assert_true(l.grant_at("trial", 10, Some(5), 1) is Ok(_))
  assert_true(l.grant_at("permanent", 5, None, 1) is Ok(_))
  assert_true(l.consume("lesson", 12, 2) is Ok(_))
  assert_true(l.reverse("undo", "lesson", 5) is Ok(_))
  let old = match l.as_of(2) {
    Ok(v) => v
    Err(_) => fail("historical replay")
  }
  assert_true(old.balance(2) is Ok(3))
  assert_eq(old.audit().length(), 3)
  assert_true(old.grant_at("independent", 3, None, 2) is Ok(_))
  assert_true(l.balance(5) is Ok(5))
  assert_true(l.as_of(-1) is Err(InvalidDay))
}

///|
test "statement reconciles openings, expiry, reversals and later grants" {
  let l = Ledger::new()
  assert_true(l.grant_at("trial", 10, Some(5), 1) is Ok(_))
  assert_true(l.grant_at("regular", 5, None, 1) is Ok(_))
  assert_true(l.consume("lesson", 4, 2) is Ok(_))
  assert_true(l.reverse("undo", "lesson", 5) is Ok(_))
  assert_true(l.grant_at("next", 3, Some(12), 8) is Ok(_))
  let report = match l.statement(2, 5) {
    Ok(v) => v
    Err(_) => fail("statement")
  }
  assert_eq(report.opening, 15)
  assert_eq(report.granted, 0L)
  assert_eq(report.consumed, 4L)
  assert_eq(report.restored, 0L)
  assert_eq(report.reversal_expired, 4L)
  assert_eq(report.expired, 6L)
  assert_eq(report.closing, 5)
  assert_eq(report.operations, 2)
  assert_true(l.statement(6, 5) is Err(InvalidDay))
  assert_true(l.statement(-1, 1) is Err(InvalidDay))
}

///|
test "statements support day zero and totals exceeding Int32" {
  let l = Ledger::new()
  assert_true(l.grant_at("max", 2147483647, None, 0) is Ok(_))
  assert_true(l.consume("first", 2147483647, 0) is Ok(_))
  assert_true(l.reverse("restore", "first", 0) is Ok(_))
  assert_true(l.consume("second", 2147483647, 0) is Ok(_))
  let s = match l.statement(0, 0) {
    Ok(v) => v
    Err(_) => fail("statement")
  }
  assert_eq(s.opening, 0)
  assert_eq(s.consumed, 4294967294L)
  assert_eq(s.restored, 2147483647L)
  assert_eq(s.closing, 0)
  assert_eq(s.expired, 0L)
}

///|
test "expiry schedule groups same-day batches and preserves permanent units" {
  let l = Ledger::new()
  assert_true(l.grant_at("later", 4, Some(10), 1) is Ok(_))
  assert_true(l.grant_at("trial", 5, Some(5), 1) is Ok(_))
  assert_true(l.grant_at("extra", 2, Some(5), 1) is Ok(_))
  assert_true(l.grant_at("permanent", 3, None, 1) is Ok(_))
  assert_true(l.consume("class", 1, 2) is Ok(_))
  assert_eq(
    l.expiry_schedule(2),
    Ok([
      { day: 5, units: 6, remaining_after: 7, },
      { day: 10, units: 4, remaining_after: 3, },
    ]),
  )
  assert_eq(
    l.expiry_schedule(5),
    Ok([{ day: 10, units: 4, remaining_after: 3, }]),
  )
  assert_true(l.expiry_schedule(1) is Err(InvalidDay))
}

///|
test "same-day expiry precedes grants and empty ranges reconcile" {
  let l = Ledger::new()
  assert_true(l.grant_at("expiring", 3, Some(2), 0) is Ok(_))
  assert_true(l.grant_at("same-day", 5, None, 2) is Ok(_))
  assert_true(l.consume("spend", 2, 2) is Ok(_))
  let s = match l.statement(2, 2) {
    Ok(v) => v
    Err(_) => fail("statement")
  }
  assert_eq(s.opening, 3)
  assert_eq(s.granted, 5L)
  assert_eq(s.consumed, 2L)
  assert_eq(s.expired, 3L)
  assert_eq(s.closing, 3)
  let future = match l.statement(3, 2147483647) {
    Ok(v) => v
    Err(_) => fail("future statement")
  }
  assert_eq(future.opening, 3)
  assert_eq(future.closing, 3)
  assert_eq(future.operations, 0)
}

///|
test "reloaded history returns the same statement and forecast without changing source" {
  let l = Ledger::new()
  assert_true(l.grant_at("finite", 5, Some(20), 1) is Ok(_))
  assert_true(l.grant_at("none", 4, None, 2) is Ok(_))
  assert_true(l.consume("visit", 6, 3) is Ok(_))
  assert_true(l.reverse("undo", "visit", 4) is Ok(_))
  let previous_json = l.export_json()
  let recovered = match Ledger::from_json(previous_json) {
    Ok(v) => v
    Err(_) => fail("replay")
  }
  for day in 0..<=22 {
    assert_eq(l.statement(0, day), recovered.statement(0, day))
  }
  assert_eq(l.expiry_schedule(4), recovered.expiry_schedule(4))
  assert_eq(l.export_json(), previous_json)
}
