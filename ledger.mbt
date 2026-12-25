///|
struct Lot {
  id : String
  units : Int32
  expires_on : Int32?
}

///|
pub struct Ledger {
  lots : Array[Lot]
}

///|
pub fn Ledger::new() -> Ledger {
  { lots: [], }
}

///|
pub fn Ledger::count(self : Ledger) -> Int32 {
  self.lots.length()
}

///|
#derive(Eq, Debug)
pub(all) enum LedgerError {
  InvalidId
  InvalidQuantity
  DuplicateId
  InvalidDay
  Overflow
  InsufficientCredit
  UnknownOperation
  AlreadyReversed
}

///|
pub fn Ledger::grant(
  self : Ledger,
  id : String,
  units : Int32,
  expires_on : Int32?,
) -> Result[Unit, LedgerError] {
  if id == "" {
    return Err(InvalidId)
  }
  if units <= 0 {
    return Err(InvalidQuantity)
  }
  for lot in self.lots {
    if lot.id == id {
      return Err(DuplicateId)
    }
  }
  if expires_on is Some(day) && day < 0 {
    return Err(InvalidDay)
  }
  let mut granted = 0
  for lot in self.lots {
    granted = granted + lot.units
  }
  if units > 2147483647 - granted {
    return Err(Overflow)
  }
  self.lots.push({ id, units, expires_on, })
  Ok(())
}

///|
fn Lot::active(self : Lot, day : Int32) -> Bool {
  match self.expires_on {
    Some(expiry) => day < expiry
    None => true
  }
}

///|
pub fn Ledger::balance(
  self : Ledger,
  day : Int32,
) -> Result[Int32, LedgerError] {
  if day < 0 {
    return Err(InvalidDay)
  }
  let mut total = 0
  for lot in self.lots {
    if lot.active(day) {
      total = total + lot.units
    }
  }
  Ok(total)
}
