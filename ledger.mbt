///|
struct Lot {
  id : String
  units : Int32
  mut remaining : Int32
  expires_on : Int32?
}

///|
pub struct Ledger {
  lots : Array[Lot]
  events : Array[AuditEntry]
  usages : Array[Usage]
  mut last_day : Int32
}

///|
pub fn Ledger::new() -> Ledger {
  { lots: [], events: [], usages: [], last_day: 0, }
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
  self.grant_at(id, units, expires_on, self.last_day)
}

///|
pub fn Ledger::grant_at(
  self : Ledger,
  id : String,
  units : Int32,
  expires_on : Int32?,
  day : Int32,
) -> Result[Unit, LedgerError] {
  if id == "" {
    return Err(InvalidId)
  }
  if units <= 0 {
    return Err(InvalidQuantity)
  }
  if self.has_id(id) {
    return Err(DuplicateId)
  }
  if day < self.last_day {
    return Err(InvalidDay)
  }
  if expires_on is Some(expiry) && expiry <= day {
    return Err(InvalidDay)
  }
  let mut granted = 0
  for lot in self.lots {
    granted = granted + lot.units
  }
  if units > 2147483647 - granted {
    return Err(Overflow)
  }
  self.lots.push({ id, units, remaining: units, expires_on, })
  self.events.push({
    id,
    kind: Granted,
    day,
    units,
    expired: 0,
    reference: None,
  })
  self.last_day = day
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
  if day < self.last_day {
    return Err(InvalidDay)
  }
  let mut total = 0
  for lot in self.lots {
    if lot.active(day) {
      total = total + lot.remaining
    }
  }
  Ok(total)
}

///|
#derive(Eq, Debug)
pub(all) struct Allocation {
  lot_id : String
  units : Int32
}

///|
pub fn Ledger::consume(
  self : Ledger,
  id : String,
  units : Int32,
  day : Int32,
) -> Result[Array[Allocation], LedgerError] {
  if id == "" {
    return Err(InvalidId)
  }
  if units <= 0 {
    return Err(InvalidQuantity)
  }
  if self.has_id(id) {
    return Err(DuplicateId)
  }
  let available = match self.balance(day) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  if units > available {
    return Err(InsufficientCredit)
  }
  let parts : Array[Allocation] = []
  let order : Array[Int32] = []
  for i in 0..<self.lots.length() {
    if self.lots[i].active(day) && self.lots[i].remaining > 0 {
      order.push(i)
    }
  }
  order.sort_by(fn(i, j) {
    let by_expiry = compare_expiry(
      self.lots[i].expires_on,
      self.lots[j].expires_on,
    )
    if by_expiry == 0 {
      i.compare(j)
    } else {
      by_expiry
    }
  })
  let mut left = units
  for i in order {
    let lot = self.lots[i]
    if left == 0 {
      break
    }
    if lot.active(day) && lot.remaining > 0 {
      let take = if lot.remaining < left { lot.remaining } else { left }
      lot.remaining = lot.remaining - take
      parts.push({ lot_id: lot.id, units: take, })
      left = left - take
    }
  }
  self.events.push({
    id,
    kind: Consumed,
    day,
    units,
    expired: 0,
    reference: None,
  })
  self.usages.push({ id, parts: parts.copy(), reversed: false, })
  self.last_day = day
  Ok(parts)
}

///|
fn compare_expiry(a : Int32?, b : Int32?) -> Int32 {
  match (a, b) {
    (Some(x), Some(y)) => x.compare(y)
    (Some(_), None) => -1
    (None, Some(_)) => 1
    (None, None) => 0
  }
}

///|
fn Ledger::has_id(self : Ledger, id : String) -> Bool {
  for entry in self.events {
    if entry.id == id {
      return true
    }
  }
  false
}

///|
struct Usage {
  id : String
  parts : Array[Allocation]
  mut reversed : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct ReversalReport {
  restored : Int32
  expired : Int32
}

///|
pub fn Ledger::reverse(
  self : Ledger,
  id : String,
  consumption_id : String,
  day : Int32,
) -> Result[ReversalReport, LedgerError] {
  if id == "" || consumption_id == "" {
    return Err(InvalidId)
  }
  if self.has_id(id) {
    return Err(DuplicateId)
  }
  if day < self.last_day {
    return Err(InvalidDay)
  }
  for usage in self.usages {
    if usage.id == consumption_id {
      if usage.reversed {
        return Err(AlreadyReversed)
      }
      let mut restored = 0
      let mut expired = 0
      for part in usage.parts {
        for lot in self.lots {
          if lot.id == part.lot_id {
            if lot.active(day) {
              lot.remaining = lot.remaining + part.units
              restored = restored + part.units
            } else {
              expired = expired + part.units
            }
            break
          }
        }
      }
      usage.reversed = true
      self.events.push({
        id,
        kind: Reversed,
        day,
        units: restored,
        expired,
        reference: Some(consumption_id),
      })
      self.last_day = day
      return Ok({ restored, expired, })
    }
  }
  Err(UnknownOperation)
}

///|
#derive(Eq, Debug)
pub(all) enum EventKind {
  Granted
  Consumed
  Reversed
}

///|
#derive(Eq, Debug)
pub(all) struct AuditEntry {
  id : String
  kind : EventKind
  day : Int32
  units : Int32
  expired : Int32
  reference : String?
}

///|
pub fn Ledger::audit(self : Ledger) -> Array[AuditEntry] {
  self.events.copy()
}

///|
#derive(Eq, Debug)
pub(all) struct CreditSummary {
  available : Int32
  expiring_soon : Int32
  expired_unused : Int32
}

///|
pub fn Ledger::summary(
  self : Ledger,
  day : Int32,
  horizon : Int32,
) -> Result[CreditSummary, LedgerError] {
  if day < self.last_day || horizon < 0 {
    return Err(InvalidDay)
  }
  let mut available = 0
  let mut expiring_soon = 0
  let mut expired_unused = 0
  for lot in self.lots {
    if lot.active(day) {
      available = available + lot.remaining
      if lot.expires_on is Some(expiry) && expiry - day <= horizon {
        expiring_soon = expiring_soon + lot.remaining
      }
    } else {
      expired_unused = expired_unused + lot.remaining
    }
  }
  Ok({ available, expiring_soon, expired_unused, })
}

///|
#derive(Eq, Debug)
pub(all) struct LotSnapshot {
  id : String
  granted : Int32
  remaining : Int32
  expires_on : Int32?
  active : Bool
}

///|
pub fn Ledger::snapshot(
  self : Ledger,
  day : Int32,
) -> Result[Array[LotSnapshot], LedgerError] {
  if day < self.last_day {
    return Err(InvalidDay)
  }
  let rows : Array[LotSnapshot] = []
  for lot in self.lots {
    rows.push({
      id: lot.id,
      granted: lot.units,
      remaining: lot.remaining,
      expires_on: lot.expires_on,
      active: lot.active(day),
    })
  }
  Ok(rows)
}

///|
#derive(Debug)
pub(all) struct Receipt {
  allocations : Array[Allocation]
  reversed : Bool
}

///|
pub fn Ledger::receipt(self : Ledger, consumption_id : String) -> Receipt? {
  for usage in self.usages {
    if usage.id == consumption_id {
      return Some({ allocations: usage.parts.copy(), reversed: usage.reversed, })
    }
  }
  None
}
