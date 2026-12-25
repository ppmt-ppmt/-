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

///|
test "consumption prioritizes earliest expiry then stable insertion order" {
  let ledger = Ledger::new()
  assert_true(ledger.grant("unlimited-date", 4, None) is Ok(_))
  assert_true(ledger.grant("later", 3, Some(20)) is Ok(_))
  assert_true(ledger.grant("first", 2, Some(10)) is Ok(_))
  assert_true(ledger.grant("second", 3, Some(10)) is Ok(_))
  match ledger.consume("visit", 6, 1) {
    Ok(p) => {
      assert_eq(p.length(), 3)
      assert_eq(p[0].lot_id, "first")
      assert_eq(p[1].lot_id, "second")
      assert_eq(p[2].lot_id, "later")
      assert_eq(p[2].units, 1)
    }
    Err(_) => fail("expected sorted allocations")
  }
  assert_true(ledger.balance(1) is Ok(6))
}

///|
test "operation IDs are unique and a rejected duplicate does not spend again" {
  let ledger = Ledger::new()
  assert_true(ledger.grant("a", 5, None) is Ok(_))
  assert_true(ledger.consume("a", 1, 0) is Err(DuplicateId))
  assert_true(ledger.consume("v", 2, 1) is Ok(_))
  assert_true(ledger.consume("v", 2, 1) is Err(DuplicateId))
  assert_true(ledger.grant("v", 3, None) is Err(DuplicateId))
  assert_true(ledger.balance(1) is Ok(3))
}

///|
test "cannot backdate mutations or query historical state" {
  let ledger = Ledger::new()
  assert_true(ledger.grant_at("a", 5, None, 3) is Ok(_))
  assert_true(ledger.grant_at("bad", 1, None, 2) is Err(InvalidDay))
  assert_true(ledger.consume("bad", 1, 2) is Err(InvalidDay))
  assert_true(ledger.balance(2) is Err(InvalidDay))
  assert_true(
    ledger.grant_at("already-expired", 1, Some(3), 3) is Err(InvalidDay),
  )
  assert_true(ledger.balance(3) is Ok(5))
}

///|
test "reversal restores active original lots exactly once" {
  let ledger = Ledger::new()
  assert_true(ledger.grant("a", 3, Some(4)) is Ok(_))
  assert_true(ledger.grant("b", 5, None) is Ok(_))
  match ledger.consume("v", 6, 1) {
    Ok(parts) => parts.clear()
    Err(_) => fail("consume")
  }
  match ledger.reverse("r", "v", 4) {
    Ok(report) => {
      assert_eq(report.restored, 3)
      assert_eq(report.expired, 3)
    }
    Err(_) => fail("reverse")
  }
  assert_true(ledger.balance(4) is Ok(5))
  assert_true(ledger.reverse("r2", "v", 4) is Err(AlreadyReversed))
  assert_true(ledger.reverse("r3", "missing", 4) is Err(UnknownOperation))
  assert_true(ledger.balance(4) is Ok(5))
}

///|
test "audit records only accepted mutations and returns an isolated array" {
  let ledger = Ledger::new()
  assert_true(ledger.grant_at("pack", 4, None, 1) is Ok(_))
  assert_true(ledger.consume("v", 2, 2) is Ok(_))
  assert_true(ledger.consume("rejected", 3, 2) is Err(InsufficientCredit))
  assert_true(ledger.reverse("undo", "v", 3) is Ok(_))
  let entries = ledger.audit()
  assert_eq(entries.length(), 3)
  assert_eq(entries[0].kind, Granted)
  assert_eq(entries[1].kind, Consumed)
  assert_eq(entries[2].kind, Reversed)
  assert_eq(entries[2].reference, Some("v"))
  entries.clear()
  assert_eq(ledger.audit().length(), 3)
}

///|
test "expiry summary distinguishes usable, soon-expiring and expired unused units" {
  let ledger = Ledger::new()
  assert_true(ledger.grant("a", 4, Some(5)) is Ok(_))
  assert_true(ledger.grant("b", 3, Some(8)) is Ok(_))
  assert_true(ledger.grant("c", 2, None) is Ok(_))
  match ledger.summary(5, 3) {
    Ok(s) => {
      assert_eq(s.available, 5)
      assert_eq(s.expiring_soon, 3)
      assert_eq(s.expired_unused, 4)
    }
    Err(_) => fail("summary")
  }
  assert_true(ledger.summary(5, -1) is Err(InvalidDay))
  assert_true(ledger.summary(2147483647, 2147483647) is Ok(_))
}

///|
test "snapshot is stable in grant order and reconciles with current balance" {
  let ledger = Ledger::new()
  assert_true(ledger.grant("x", 4, Some(6)) is Ok(_))
  assert_true(ledger.grant("y", 3, None) is Ok(_))
  assert_true(ledger.consume("v", 2, 1) is Ok(_))
  match ledger.snapshot(6) {
    Ok(rows) => {
      assert_eq(rows.length(), 2)
      assert_eq(rows[0].id, "x")
      assert_eq(rows[0].remaining, 2)
      assert_false(rows[0].active)
      assert_eq(rows[1].remaining, 3)
      assert_true(rows[1].active)
      let mut available = 0
      for row in rows {
        if row.active {
          available = available + row.remaining
        }
      }
      assert_true(ledger.balance(6) is Ok(3))
      assert_eq(available, 3)
      rows.clear()
    }
    Err(_) => fail("snapshot")
  }
  assert_eq(ledger.count(), 2)
}

///|
test "receipt returns detached allocation details and reversal status" {
  let ledger = Ledger::new()
  assert_true(ledger.grant("p", 2, None) is Ok(_))
  assert_true(ledger.consume("v", 1, 0) is Ok(_))
  match ledger.receipt("v") {
    Some(r) => {
      assert_false(r.reversed)
      r.allocations.clear()
    }
    None => fail("receipt")
  }
  assert_true(ledger.reverse("r", "v", 1) is Ok(_))
  match ledger.receipt("v") {
    Some(r) => {
      assert_true(r.reversed)
      assert_eq(r.allocations.length(), 1)
    }
    None => fail("receipt")
  }
  assert_true(ledger.receipt("unknown") is None)
}

///|
test "rejected future operations do not advance ledger clock" {
  let l = Ledger::new()
  assert_true(l.grant_at("a", 2, Some(10), 0) is Ok(_))
  assert_true(l.consume("future-fail", 1, 10) is Err(InsufficientCredit))
  assert_true(l.consume("earlier", 1, 5) is Ok(_))
  assert_true(l.reverse("undo-fail", "unknown", 11) is Err(UnknownOperation))
  assert_true(l.balance(5) is Ok(1))
}

///|
test "repeated consumption and reversal conserve original grant capacity" {
  let l = Ledger::new()
  assert_true(l.grant("a", 5, None) is Ok(_))
  for i in 0..<100 {
    let use_id = "use-" + i.to_string()
    let reverse_id = "reverse-" + i.to_string()
    assert_true(l.consume(use_id, 4, i) is Ok(_))
    assert_true(l.balance(i) is Ok(1))
    assert_true(l.reverse(reverse_id, use_id, i) is Ok(_))
    assert_true(l.balance(i) is Ok(5))
  }
  assert_eq(l.audit().length(), 201)
}

///|
test "latest finite expiry still spends before non-expiring lots" {
  let l = Ledger::new()
  assert_true(l.grant("unlimited", 1, None) is Ok(_))
  assert_true(l.grant("finite", 1, Some(2147483647)) is Ok(_))
  match l.consume("one", 1, 0) {
    Ok(p) => assert_eq(p[0].lot_id, "finite")
    Err(_) => fail("allocation")
  }
}
