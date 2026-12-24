///|
#derive(Eq, ToJson)
pub struct DbConflict {
  core_rev : Int32
  migration_id : Int32
  operation_id : Int32
  kind : String
}

///|
fn database_work(kind : String) -> Bool {
  kind == "db.query" || kind == "db.exec" || kind == "db.batch"
}

///|
pub fn[Model, Event] db_conflicts(
  core : @core.Core[Model, Event],
  step : @core.StepResult,
) -> Array[DbConflict] {
  let mut migration = None
  let mut work = false
  for request in step.effects {
    if request.kind == "db.migrate" && migration is None {
      migration = Some(request.id)
    } else if database_work(request.kind) {
      work = true
    }
  }
  guard migration is Some(_) || work else { return [] }
  let pending = core.pending_effects()
  let started = migration is Some(_)
  if !started {
    for request in pending {
      if request.kind == "db.migrate" {
        migration = Some(request.id)
        break
      }
    }
  }
  guard migration is Some(migration_id) else { return [] }
  let conflicts : Array[DbConflict] = []
  if started {
    for request in pending {
      if database_work(request.kind) {
        conflicts.push({
          core_rev: step.rev,
          migration_id,
          operation_id: request.id,
          kind: request.kind,
        })
      }
    }
  }
  for request in step.effects {
    if (!started || !request.expects_result) && database_work(request.kind) {
      conflicts.push({
        core_rev: step.rev,
        migration_id,
        operation_id: request.id,
        kind: request.kind,
      })
    }
  }
  conflicts
}
