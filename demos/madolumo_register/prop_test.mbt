///|
fn prop_sanitize_otp_digits(raw : String) -> Bool {
  let cleaned = @madolumo_register.sanitize_otp_digits(raw)
  if cleaned.length() > 6 {
    return false
  }
  for c in cleaned {
    if c < '0' || c > '9' {
      return false
    }
  }
  true
}

///|
test "prop_sanitize_otp_digits only emits 0..=6 ASCII digits" {
  @qc.quick_check_fn(prop_sanitize_otp_digits, max_success=200)
}

///|
fn prop_valid_email_shape(s : String) -> Bool {
  if !@madolumo_register.is_email_shape_valid(s) {
    return true
  }
  let trimmed = s.trim()
  let mut at_count = 0
  let mut dot_count = 0
  for c in trimmed {
    if c == ' ' || c == '\t' || c == '\n' || c == '\r' {
      return false
    }
    if c == '@' {
      at_count = at_count + 1
    } else if c == '.' {
      dot_count = dot_count + 1
    }
  }
  at_count == 1 && dot_count >= 1
}

///|
test "prop_valid_email_has_no_whitespace_and_has_at_and_dot" {
  @qc.quick_check_fn(prop_valid_email_shape, max_success=200)
}

///|
fn prop_domain_chips_mutually_exclusive(raw : String) -> Bool {
  let chips = @madolumo_register.domain_chips_for(None, raw, "en")
  let valid = @madolumo_register.is_email_shape_valid(raw)
  !(chips.length() > 0 && valid)
}

///|
test "prop_domain_chips_mutually_exclusive_with_valid_email" {
  @qc.quick_check_fn(prop_domain_chips_mutually_exclusive, max_success=200)
}

///|
fn prop_register_state_invariants(ops : Array[Int32]) -> Bool {
  let core = @core.Core::new(@madolumo_register.spec())
  ignore(core.snapshot())
  for raw in ops {
    let op = (raw % 10 + 10) % 10
    match op {
      0 => ignore(core.dispatch(OpenEmailSheet))
      1 => ignore(core.dispatch(EditEmail("alice")))
      2 => ignore(core.dispatch(PickDomain("gmail.com")))
      3 => ignore(core.dispatch(SubmitEmail))
      4 => ignore(core.dispatch(EditCode("123456")))
      5 => ignore(core.dispatch(ChangeEmail))
      6 => ignore(core.dispatch(CloseEmailSheet))
      7 => ignore(core.dispatch(ContinueWithApple))
      8 => ignore(core.dispatch(CompanionStart))
      _ => ignore(core.dispatch(ResetDemo))
    }
    let m = core.model()
    if m.rerolls_left < 0 || m.rerolls_left > 2 {
      return false
    }
    if m.resend_countdown < 0 {
      return false
    }
    if m.code.length() > 6 {
      return false
    }
  }
  true
}

///|
test "prop_register_state_invariants hold under arbitrary action sequences" {
  @qc.quick_check_fn(prop_register_state_invariants, max_success=150)
}
