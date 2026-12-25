///|
fn[T] require_ok(result : Result[T, @ledger.LedgerError]) -> T {
  match result {
    Ok(value) => value
    Err(_) => abort("unexpected ledger operation error")
  }
}

///|
fn lesson_demo() -> Unit {
  let ledger = @ledger.Ledger::new()
  require_ok(ledger.grant_at("spring-pack", 10, Some(30), 1))
  require_ok(ledger.grant_at("extra-pack", 5, None, 2))
  let allocations = require_ok(ledger.consume("class-001", 3, 5))
  println(
    "Lesson: used " +
    allocations[0].units.to_string() +
    " from " +
    allocations[0].lot_id,
  )
  println("Lesson: remaining " + require_ok(ledger.balance(5)).to_string())
}

///|
fn passes_demo() -> Unit {
  let ledger = @ledger.Ledger::new()
  require_ok(ledger.grant_at("trial", 2, Some(5), 0))
  require_ok(ledger.grant_at("monthly", 4, Some(30), 0))
  let s = require_ok(ledger.summary(5, 30))
  println(
    "Passes: available " +
    s.available.to_string() +
    ", expired " +
    s.expired_unused.to_string(),
  )
}

///|
fn quota_demo() -> Unit {
  let ledger = @ledger.Ledger::new()
  require_ok(ledger.grant("credits", 7, None))
  ignore(require_ok(ledger.consume("job-a", 5, 1)))
  let report = require_ok(ledger.reverse("cancel-a", "job-a", 2))
  println(
    "Quota: restored " +
    report.restored.to_string() +
    ", available " +
    require_ok(ledger.balance(2)).to_string(),
  )
}

///|
fn main {
  lesson_demo()
  passes_demo()
  quota_demo()
}
