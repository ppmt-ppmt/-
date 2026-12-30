///|
test "JSON round trip preserves original allocations and reversal rules" {
  let ledger = Ledger::new()
  assert_true(ledger.grant_at("trial", 2, Some(3), 1) is Ok(_))
  assert_true(ledger.grant_at("paid", 4, None, 1) is Ok(_))
  assert_true(ledger.consume("lesson", 3, 2) is Ok(_))
  assert_true(ledger.consume("failed", 100, 2) is Err(InsufficientCredit))
  let saved = ledger.export_json()
  let restored = match Ledger::from_json(saved) {
    Ok(value) => value
    Err(_) => fail("expected valid saved ledger")
  }
  assert_true(restored.balance(2) is Ok(3))
  assert_eq(restored.audit(), ledger.audit())
  assert_eq(restored.snapshot(2), ledger.snapshot(2))
  match restored.receipt("lesson") {
    Some(receipt) => {
      assert_eq(receipt.allocations.length(), 2)
      assert_eq(receipt.allocations[0].lot_id, "trial")
      assert_eq(receipt.allocations[0].units, 2)
      assert_false(receipt.reversed)
    }
    None => fail("missing consumption receipt")
  }
  assert_true(
    restored.reverse("refund", "lesson", 3) is Ok({ restored: 1, expired: 2, }),
  )
  assert_true(restored.balance(3) is Ok(4))
  assert_true(restored.reverse("again", "lesson", 3) is Err(AlreadyReversed))
  assert_true(restored.balance(2) is Err(InvalidDay))
  assert_true(ledger.balance(2) is Ok(3))
}

///|
test "JSON replay rejects corrupt or invalid histories" {
  assert_true(Ledger::from_json("{broken") is Err(_))
  assert_true(Ledger::from_json("{\"version\":2,\"operations\":[]}") is Err(_))
  assert_true(
    Ledger::from_json(
      "{\"version\":1,\"operations\":[{\"kind\":\"consume\",\"id\":\"a\",\"units\":1,\"day\":0}]}",
    )
    is Err(_),
  )
  assert_true(
    Ledger::from_json("{\"version\":1,\"version\":1,\"operations\":[]}")
    is Err(_),
  )
}

///|
test "persisted completed reversal retains duplicate protection and Unicode IDs" {
  let original = Ledger::new()
  assert_true(original.grant_at("课时\"A\n", 2, None, 0) is Ok(_))
  assert_true(original.consume("上课", 1, 1) is Ok(_))
  assert_true(original.reverse("撤销", "上课", 2) is Ok(_))
  let data = original.export_json()
  let restored = match Ledger::from_json(data) {
    Ok(value) => value
    Err(_) => fail("cannot load valid reversed ledger")
  }
  assert_true(restored.balance(2) is Ok(2))
  assert_true(
    restored.reverse("再撤销", "上课", 2) is Err(AlreadyReversed),
  )
  assert_true(restored.consume("上课", 1, 2) is Err(DuplicateId))
  assert_true(restored.grant_at("课时\"A\n", 1, None, 2) is Err(DuplicateId))
  assert_eq(restored.export_json(), data)
  assert_eq(restored.audit(), original.audit())
}

///|
test "JSON replay fails with index and reason on invalid later operation" {
  let saved : SavedLedger = {
    version: 1,
    operations: [
      {
        kind: "grant",
        id: "pack",
        day: 2,
        units: 2,
        expires_on: None,
        reference: None,
      },
      {
        kind: "consume",
        id: "lesson",
        day: 2,
        units: 3,
        expires_on: None,
        reference: None,
      },
    ],
  }
  assert_true(
    Ledger::from_json(@json.to_json(saved).stringify())
    is Err(InvalidOperation(1, InsufficientCredit)),
  )
  saved.operations[1] = {
    kind: "grant",
    id: "pack",
    day: 2,
    units: 1,
    expires_on: None,
    reference: None,
  }
  assert_true(
    Ledger::from_json(@json.to_json(saved).stringify())
    is Err(InvalidOperation(1, DuplicateId)),
  )
  saved.operations[1] = {
    kind: "consume",
    id: "lesson",
    day: 1,
    units: 1,
    expires_on: None,
    reference: None,
  }
  assert_true(
    Ledger::from_json(@json.to_json(saved).stringify())
    is Err(InvalidOperation(1, InvalidDay)),
  )
  saved.operations[1] = {
    kind: "reverse",
    id: "refund",
    day: 2,
    units: 0,
    expires_on: None,
    reference: Some("absent"),
  }
  assert_true(
    Ledger::from_json(@json.to_json(saved).stringify())
    is Err(InvalidOperation(1, UnknownOperation)),
  )
  saved.operations[1] = {
    kind: "other",
    id: "lesson",
    day: 2,
    units: 1,
    expires_on: None,
    reference: None,
  }
  assert_true(
    Ledger::from_json(@json.to_json(saved).stringify())
    is Err(InvalidCommand(1)),
  )
}

///|
test "empty ledger saves and restores" {
  let saved = Ledger::new().export_json()
  match Ledger::from_json(saved) {
    Ok(ledger) => {
      assert_true(ledger.balance(0) is Ok(0))
      assert_eq(ledger.count(), 0)
      assert_eq(ledger.audit().length(), 0)
    }
    Err(_) => fail("empty ledger round trip failed")
  }
}
