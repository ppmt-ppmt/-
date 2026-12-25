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
