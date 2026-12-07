///|
test "reminder update adds, toggles, flags, and filters" {
  let model = @reminder.ReminderModel::new()
  assert_eq(model.reminders.length(), 5)
  assert_eq(@reminder.visible_reminders(model).length(), 3)

  let model = @reminder.reminder_update(
    @reminder.ReminderMsg::EditDraft("  Call accountant  "),
    model,
  )
  let model = @reminder.reminder_update(
    @reminder.ReminderMsg::AddReminder,
    model,
  )
  assert_eq(model.reminders.length(), 6)
  assert_eq(model.draft, "")
  let added = model.reminders[5]
  assert_eq(added.title, "Call accountant")
  assert_eq(added.list, "Personal")
  assert_eq(added.today, true)

  let model = @reminder.reminder_update(
    @reminder.ReminderMsg::ToggleDone(1),
    model,
  )
  assert_eq(model.reminders[0].done, true)
  let model = @reminder.reminder_update(
    @reminder.ReminderMsg::ToggleFlag(2),
    model,
  )
  assert_eq(model.reminders[1].flagged, true)

  let model = @reminder.reminder_update(
    @reminder.ReminderMsg::SelectList("Work"),
    model,
  )
  let work = @reminder.visible_reminders(model)
  assert_eq(work.length(), 2)
  assert_true(work.iter().all(fn(item) { item.list == "Work" }))

  let model = @reminder.reminder_update(
    @reminder.ReminderMsg::SelectSmart(@reminder.SmartList::Flagged),
    model,
  )
  let flagged = @reminder.visible_reminders(model)
  assert_true(flagged.iter().all(fn(item) { item.flagged }))
}
