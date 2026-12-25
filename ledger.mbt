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
  self.lots.push({ id, units, expires_on, })
  Ok(())
}
