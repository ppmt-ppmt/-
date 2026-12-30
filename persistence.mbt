///|
#derive(Eq, Debug)
pub(all) enum PersistenceError {
  InvalidFormat
  UnsupportedVersion(Int32)
  InvalidCommand(Int32)
  InvalidOperation(Int32, LedgerError)
}

///|
// Only commands are persisted. Derived balances and allocations are replayed
// through the same validation code as normal operations.
#derive(@json.ToJson, @json.FromJson)
priv struct SavedCommand {
  kind : String
  id : String
  day : Int32
  units : Int32
  expires_on : Int32?
  reference : String?
}

///|
#derive(@json.ToJson, @json.FromJson)
priv struct SavedLedger {
  version : Int32
  operations : Array[SavedCommand]
}

///|
pub fn Ledger::export_json(self : Ledger) -> String {
  let operations : Array[SavedCommand] = []
  // The grant events and lots are appended in the same order; looking up
  // expiry by this index avoids repeatedly searching the ledger.
  let mut grant_index = 0
  for event in self.events {
    let command = match event.kind {
      Granted => {
        let expires_on = self.lots[grant_index].expires_on
        grant_index += 1
        {
          kind: "grant",
          id: event.id,
          day: event.day,
          units: event.units,
          expires_on,
          reference: None,
        }
      }
      Consumed =>
        {
          kind: "consume",
          id: event.id,
          day: event.day,
          units: event.units,
          expires_on: None,
          reference: None,
        }
      Reversed =>
        {
          kind: "reverse",
          id: event.id,
          day: event.day,
          units: 0,
          expires_on: None,
          reference: event.reference,
        }
    }
    operations.push(command)
  }
  let saved : SavedLedger = { version: 1, operations, }
  @json.to_json(saved).stringify()
}

///|
pub fn Ledger::from_json(text : String) -> Result[Ledger, PersistenceError] {
  let value = @json.parse(text, reject_duplicate_keys=true) catch {
    _ => return Err(InvalidFormat)
  }
  let saved : SavedLedger = @json.from_json(value) catch {
    _ => return Err(InvalidFormat)
  }
  if saved.version != 1 {
    return Err(UnsupportedVersion(saved.version))
  }
  let ledger = Ledger::new()
  for i in 0..<saved.operations.length() {
    let op = saved.operations[i]
    let result : Result[Unit, LedgerError] = match op.kind {
      "grant" if op.reference is None =>
        ledger.grant_at(op.id, op.units, op.expires_on, op.day)
      "consume" if op.expires_on is None && op.reference is None =>
        ledger.consume(op.id, op.units, op.day).map(fn(_) { () })
      "reverse" if op.expires_on is None && op.units == 0 =>
        match op.reference {
          Some(reference) =>
            ledger.reverse(op.id, reference, op.day).map(fn(_) { () })
          None => return Err(InvalidCommand(i))
        }
      _ => return Err(InvalidCommand(i))
    }
    if result is Err(error) {
      return Err(InvalidOperation(i, error))
    }
  }
  Ok(ledger)
}
