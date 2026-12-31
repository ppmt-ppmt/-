///|
/// Rebuild an independent ledger through the end of the requested day.
/// The source is not changed; any later operations are excluded.
pub fn Ledger::as_of(self : Ledger, day : Int32) -> Result[Ledger, LedgerError] {
  if day < 0 {
    return Err(InvalidDay)
  }
  let copy = Ledger::new()
  let mut grant_index = 0
  for event in self.events {
    if event.day > day {
      break
    }
    let accepted = match event.kind {
      Granted => {
        let lot = self.lots[grant_index]
        grant_index += 1
        copy.grant_at(event.id, event.units, lot.expires_on, event.day)
      }
      Consumed =>
        copy.consume(event.id, event.units, event.day).map(fn(_) { () })
      Reversed =>
        match event.reference {
          Some(id) => copy.reverse(event.id, id, event.day).map(fn(_) { () })
          None => Err(UnknownOperation)
        }
    }
    if accepted is Err(error) {
      return Err(error)
    }
  }
  Ok(copy)
}

///|
/// A reconciled range of accepted operations, inclusive of both days.
/// Flow totals are Int64 because the same units may be reused after reversal.
#derive(Eq, Debug)
pub(all) struct CreditStatement {
  opening : Int32
  granted : Int64
  consumed : Int64
  restored : Int64
  expired : Int64
  reversal_expired : Int64
  closing : Int32
  operations : Int32
}

///|
pub fn Ledger::statement(
  self : Ledger,
  from_day : Int32,
  to_day : Int32,
) -> Result[CreditStatement, LedgerError] {
  if from_day < 0 || to_day < from_day {
    return Err(InvalidDay)
  }
  let opening = if from_day == 0 {
    0
  } else {
    match self.as_of(from_day - 1).bind(fn(l) { l.balance(from_day - 1) }) {
      Ok(n) => n
      Err(error) => return Err(error)
    }
  }
  let closing = match self.as_of(to_day).bind(fn(l) { l.balance(to_day) }) {
    Ok(n) => n
    Err(error) => return Err(error)
  }
  let mut granted = 0L
  let mut consumed = 0L
  let mut restored = 0L
  let mut reversal_expired = 0L
  let mut operations = 0
  for event in self.events {
    if event.day < from_day {
      continue
    }
    if event.day > to_day {
      break
    }
    operations += 1
    match event.kind {
      Granted => granted += event.units.to_int64()
      Consumed => consumed += event.units.to_int64()
      Reversed => {
        restored += event.units.to_int64()
        reversal_expired += event.expired.to_int64()
      }
    }
  }
  // No credits are created or destroyed outside grants, consumption,
  // reversals and natural expiry. Reconcile the remaining expired units.
  let expired = opening.to_int64() +
    granted -
    consumed +
    restored -
    closing.to_int64()
  Ok({
    opening,
    granted,
    consumed,
    restored,
    expired,
    reversal_expired,
    closing,
    operations,
  })
}

///|
/// Remaining active units that expire together, and the projected balance
/// immediately after their expiry if no more operations occur.
#derive(Eq, Debug, @json.ToJson)
pub(all) struct ExpiryBucket {
  day : Int32
  units : Int32
  remaining_after : Int32
}

///|
pub fn Ledger::expiry_schedule(
  self : Ledger,
  day : Int32,
) -> Result[Array[ExpiryBucket], LedgerError] {
  let mut balance = match self.balance(day) {
    Ok(n) => n
    Err(error) => return Err(error)
  }
  let lots : Array[(Int32, Int32)] = []
  for lot in self.lots {
    if lot.expires_on is Some(expiry) && expiry > day && lot.remaining > 0 {
      lots.push((expiry, lot.remaining))
    }
  }
  lots.sort_by(fn(a, b) { a.0.compare(b.0) })
  let schedule : Array[ExpiryBucket] = []
  for entry in lots {
    let (expiry, units) = entry
    balance -= units
    let i = schedule.length() - 1
    if i >= 0 && schedule[i].day == expiry {
      schedule[i] = {
        day: expiry,
        units: schedule[i].units + units,
        remaining_after: balance,
      }
    } else {
      schedule.push({ day: expiry, units, remaining_after: balance, })
    }
  }
  Ok(schedule)
}
