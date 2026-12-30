///|
#derive(@json.ToJson)
priv struct WebAllocation {
  lot_id : String
  units : Int32
}

///|
#derive(@json.ToJson)
priv struct WebLot {
  id : String
  granted : Int32
  remaining : Int32
  expires_on : Int32?
  active : Bool
}

///|
#derive(@json.ToJson)
priv struct WebEvent {
  id : String
  kind : String
  day : Int32
  units : Int32
  expired : Int32
  reference : String?
  allocations : Array[WebAllocation]
  reversed : Bool
}

///|
#derive(@json.ToJson)
priv struct WebResponse {
  ok : Bool
  error : String
  saved : String
  available : Int32
  expiring_soon : Int32
  expired_unused : Int32
  lots : Array[WebLot]
  events : Array[WebEvent]
  allocations : Array[WebAllocation]
  restored : Int32
  expired : Int32
}

///|
fn error_code(error : @ledger.LedgerError) -> String {
  match error {
    InvalidId => "InvalidId"
    InvalidQuantity => "InvalidQuantity"
    DuplicateId => "DuplicateId"
    InvalidDay => "InvalidDay"
    Overflow => "Overflow"
    InsufficientCredit => "InsufficientCredit"
    UnknownOperation => "UnknownOperation"
    AlreadyReversed => "AlreadyReversed"
  }
}

///|
fn failure(saved : String, error : String) -> String {
  let result : WebResponse = {
    ok: false,
    error,
    saved,
    available: 0,
    expiring_soon: 0,
    expired_unused: 0,
    lots: [],
    events: [],
    allocations: [],
    restored: 0,
    expired: 0,
  }
  @json.to_json(result).stringify()
}

///|
fn web_allocations(items : Array[@ledger.Allocation]) -> Array[WebAllocation] {
  items.map(fn(a) { { lot_id: a.lot_id, units: a.units, } })
}

///|
// This stateless browser boundary always replays a validated saved ledger.
// JavaScript never applies credit allocation or reversal arithmetic itself.
#export_name("apply")
pub fn apply(
  saved : String,
  action : String,
  id : String,
  units : Int32,
  day : Int32,
  expiry : Int32,
  reference : String,
) -> String {
  let ledger = if saved == "" {
    @ledger.Ledger::new()
  } else {
    match @ledger.Ledger::from_json(saved) {
      Ok(value) => value
      Err(_) => return failure(saved, "InvalidStorage")
    }
  }
  let mut allocations = []
  let mut restored = 0
  let mut expired = 0
  let result : Result[Unit, @ledger.LedgerError] = match action {
    "inspect" => Ok(())
    "grant" =>
      ledger.grant_at(
        id,
        units,
        if expiry == -1 {
          None
        } else {
          Some(expiry)
        },
        day,
      )
    "consume" =>
      ledger
      .consume(id, units, day)
      .map(fn(items) { allocations = web_allocations(items) })
    "reverse" =>
      ledger
      .reverse(id, reference, day)
      .map(fn(report) {
        restored = report.restored
        expired = report.expired
      })
    _ => return failure(saved, "UnknownAction")
  }
  if result is Err(error) {
    return failure(saved, error_code(error))
  }
  let summary = match ledger.summary(day, 7) {
    Ok(value) => value
    Err(error) => return failure(saved, error_code(error))
  }
  let lots : Array[WebLot] = match ledger.snapshot(day) {
    Ok(items) =>
      items.map(fn(lot) {
        {
          id: lot.id,
          granted: lot.granted,
          remaining: lot.remaining,
          expires_on: lot.expires_on,
          active: lot.active,
        }
      })
    Err(error) => return failure(saved, error_code(error))
  }
  let events : Array[WebEvent] = ledger
    .audit()
    .map(fn(event) {
      let kind = match event.kind {
        Granted => "grant"
        Consumed => "consume"
        Reversed => "reverse"
      }
      let receipt = if kind == "consume" {
        ledger.receipt(event.id)
      } else {
        None
      }
      let (allocations, reversed) = match receipt {
        Some(r) => (web_allocations(r.allocations), r.reversed)
        None => ([], false)
      }
      {
        id: event.id,
        kind,
        day: event.day,
        units: event.units,
        expired: event.expired,
        reference: event.reference,
        allocations,
        reversed,
      }
    })
  let response : WebResponse = {
    ok: true,
    error: "",
    saved: ledger.export_json(),
    available: summary.available,
    expiring_soon: summary.expiring_soon,
    expired_unused: summary.expired_unused,
    lots,
    events,
    allocations,
    restored,
    expired,
  }
  @json.to_json(response).stringify()
}
