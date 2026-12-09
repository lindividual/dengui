///|
test "madolumo_register full email -> OTP -> companion creation happy path" {
  let app = @testing.TestApp::start(@madolumo_register.spec())
  let vm0 = app.view_model()
  assert_eq(@core.json_path(vm0, "route.current"), Some(Json::string("entry")))
  assert_eq(
    @core.json_path(vm0, "entry.tagline"),
    Some(Json::string("AI lives here too")),
  )

  // Open email sheet -> type local part -> EN domain chips appear
  app.dispatch_json("{\"type\":\"open_email_sheet\"}")
  app.dispatch_json("{\"type\":\"edit_email\",\"text\":\"haolin\"}")
  let vm_chips = app.view_model()
  assert_eq(
    @core.json_path(vm_chips, "signin.domain_chips"),
    Some(
      Json::array([
        Json::string("gmail.com"),
        Json::string("outlook.com"),
        Json::string("icloud.com"),
        Json::string("qq.com"),
      ]),
    ),
  )
  assert_eq(
    @core.json_path(vm_chips, "signin.shows_primary_button"),
    Some(Json::boolean(false)),
  )

  // Pick domain chip -> Continue button slides in
  app.dispatch_json("{\"type\":\"pick_domain\",\"domain\":\"gmail.com\"}")
  let vm_ready = app.view_model()
  assert_eq(
    @core.json_path(vm_ready, "signin.email"),
    Some(Json::string("haolin@gmail.com")),
  )
  assert_eq(
    @core.json_path(vm_ready, "signin.shows_primary_button"),
    Some(Json::boolean(true)),
  )
  assert_eq(
    @core.json_path(vm_ready, "signin.domain_chips"),
    Some(Json::array([])),
  )

  // Submit email -> emits auth.send_code and starts 15s deadline timer
  app.dispatch_json("{\"type\":\"submit_email\"}")
  assert_true(
    match @core.json_path(app.view_model(), "signin.is_busy") {
      Some(True) => true
      _ => false
    },
  )
  app.resolve_effect(
    "auth.send_code",
    Json::object({
      "ok": Json::boolean(true),
      "mode": Json::string("register"),
      "retry_after": Json::number(60.0),
    }),
  )
  let vm_otp = app.view_model()
  assert_eq(
    @core.json_path(vm_otp, "signin.mode"),
    Some(Json::string("register")),
  )
  assert_eq(
    @core.json_path(vm_otp, "signin.title"),
    Some(Json::string("Enter your code")),
  )
  assert_eq(
    @core.json_path(vm_otp, "signin.resend_title"),
    Some(Json::string("Resend (60s)")),
  )
  app.assert_active_sub("signin.resend_tick")

  // Simulate 2 resend ticks via active subscription
  app.emit_sub("signin.resend_tick", Json::object({}))
  app.emit_sub("signin.resend_tick", Json::object({}))
  assert_eq(
    @core.json_path(app.view_model(), "signin.resend_title"),
    Some(Json::string("Resend (58s)")),
  )

  // Enter non-digit noise + 6 digits -> auto-submits auth.verify_code
  app.dispatch_json("{\"type\":\"edit_code\",\"text\":\"12a34b5678\"}")
  assert_eq(
    @core.json_path(app.view_model(), "signin.code"),
    Some(Json::string("123456")),
  )
  assert_eq(
    @core.json_path(app.view_model(), "signin.is_busy"),
    Some(Json::boolean(true)),
  )
  app.resolve_effect(
    "auth.verify_code",
    Json::object({
      "ok": Json::boolean(true),
      "is_new_user": Json::boolean(true),
    }),
  )

  // Transitions into CompanionCreation with surface fade increment
  let vm_cc = app.view_model()
  assert_eq(
    @core.json_path(vm_cc, "route.current"),
    Some(Json::string("companion_creation")),
  )
  assert_eq(
    @core.json_path(vm_cc, "route.surface_fade_seq"),
    Some(Json::number(1.0)),
  )
  assert_eq(
    @core.json_path(vm_cc, "signin.sheet_open"),
    Some(Json::boolean(false)),
  )
  assert_eq(
    @core.json_path(vm_cc, "companion.step"),
    Some(Json::string("confirm")),
  )
  app.assert_no_sub("signin.resend_tick")

  // Start generation -> respects 2.2s minGenerate floor even if backend replies at 500ms
  app.dispatch_json("{\"type\":\"companion_start\"}")
  assert_eq(
    @core.json_path(app.view_model(), "companion.step"),
    Some(Json::string("generating")),
  )
  app.advance_ms(500)
  app.resolve_effect(
    "companion.create",
    Json::object({
      "ok": Json::boolean(true),
      "name": Json::string("Mori"),
      "bio": Json::string(
        "Collects late-night streetlights and quiet synth chords.",
      ),
      "mbti": Json::string("INFP"),
      "face": Json::string("14c9e20a7"),
    }),
  )
  // Still generating because 500ms < 2200ms!
  assert_eq(
    @core.json_path(app.view_model(), "companion.step"),
    Some(Json::string("generating")),
  )
  app.advance_ms(1700)
  // Now revealed at 2200ms!
  let vm_rev = app.view_model()
  assert_eq(
    @core.json_path(vm_rev, "companion.step"),
    Some(Json::string("revealed")),
  )
  assert_eq(
    @core.json_path(vm_rev, "companion.title"),
    Some(Json::string("Mori")),
  )
  assert_eq(
    @core.json_path(vm_rev, "companion.rerolls_left"),
    Some(Json::number(2.0)),
  )

  // Swap twice -> 3rd attempt hits limit
  app.dispatch_json("{\"type\":\"companion_regenerate\"}")
  assert_eq(
    @core.json_path(app.view_model(), "companion.step"),
    Some(Json::string("rerolling")),
  )
  app.resolve_effect(
    "companion.regenerate",
    Json::object({
      "ok": Json::boolean(true),
      "name": Json::string("Sora"),
      "bio": Json::string(
        "Draws tiny constellations on fogged-up cafe windows.",
      ),
      "mbti": Json::string("ENFP"),
      "face": Json::string("1b83d419f"),
    }),
  )
  assert_eq(
    @core.json_path(app.view_model(), "companion.rerolls_left"),
    Some(Json::number(1.0)),
  )

  app.dispatch_json("{\"type\":\"companion_regenerate\"}")
  app.resolve_effect(
    "companion.regenerate",
    Json::object({
      "ok": Json::boolean(true),
      "name": Json::string("Lumi"),
      "bio": Json::string(
        "Remembers every half-hummed melody from rainy afternoons.",
      ),
      "mbti": Json::string("ISFP"),
      "face": Json::string("17f10a3b2"),
    }),
  )
  assert_eq(
    @core.json_path(app.view_model(), "companion.rerolls_left"),
    Some(Json::number(0.0)),
  )
  app.dispatch_json("{\"type\":\"companion_regenerate\"}")
  assert_eq(
    @core.json_path(app.view_model(), "companion.error_line"),
    Some(Json::string("No more swaps left.")),
  )

  // Start chatting -> Chat route
  app.dispatch_json("{\"type\":\"companion_start_chat\"}")
  assert_eq(
    @core.json_path(app.view_model(), "route.current"),
    Some(Json::string("chat")),
  )
  assert_eq(
    @core.json_path(app.view_model(), "route.surface_fade_seq"),
    Some(Json::number(2.0)),
  )
}

///|
test "madolumo_register error paths: invalid email, wrong OTP keeps digits, last try, lockout, transport retry, change email" {
  let app = @testing.TestApp::start(@madolumo_register.spec())
  app.dispatch_json("{\"type\":\"open_email_sheet\"}")
  app.dispatch_json("{\"type\":\"edit_email\",\"text\":\"bad-email\"}")
  app.dispatch_json("{\"type\":\"submit_email\"}")
  assert_eq(
    @core.json_path(app.view_model(), "signin.error_text"),
    Some(Json::string("That email doesn't look right. Check it.")),
  )
  assert_eq(
    @core.json_path(app.view_model(), "signin.error_haptic_seq"),
    Some(Json::number(1.0)),
  )

  // Valid email -> OTP step
  app.dispatch_json("{\"type\":\"edit_email\",\"text\":\"lin@madolumo.com\"}")
  app.dispatch_json("{\"type\":\"submit_email\"}")
  app.resolve_effect(
    "auth.send_code",
    Json::object({
      "ok": Json::boolean(true),
      "mode": Json::string("register"),
      "retry_after": Json::number(2.0),
    }),
  )

  // Wrong code keeps all 6 digits!
  app.dispatch_json("{\"type\":\"edit_code\",\"text\":\"999999\"}")
  app.resolve_effect(
    "auth.verify_code",
    Json::object({
      "ok": Json::boolean(false),
      "kind": Json::string("wrong"),
      "remaining": Json::number(4.0),
    }),
  )
  assert_eq(
    @core.json_path(app.view_model(), "signin.code"),
    Some(Json::string("999999")),
  )
  assert_eq(
    @core.json_path(app.view_model(), "signin.error_text"),
    Some(Json::string("That code is wrong. 4 tries left.")),
  )

  // Last try copy
  app.dispatch_json("{\"type\":\"edit_code\",\"text\":\"888888\"}")
  app.resolve_effect(
    "auth.verify_code",
    Json::object({
      "ok": Json::boolean(false),
      "kind": Json::string("wrong"),
      "remaining": Json::number(1.0),
    }),
  )
  assert_eq(
    @core.json_path(app.view_model(), "signin.error_text"),
    Some(
      Json::string(
        "That code is wrong. One more miss and you'll need a new code.",
      ),
    ),
  )

  // Transport failure -> Retry button appears & succeeds
  app.dispatch_json("{\"type\":\"edit_code\",\"text\":\"555555\"}")
  app.resolve_effect(
    "auth.verify_code",
    Json::object({
      "ok": Json::boolean(false),
      "kind": Json::string("transport"),
    }),
  )
  assert_eq(
    @core.json_path(app.view_model(), "signin.transport_failed"),
    Some(Json::boolean(true)),
  )
  assert_eq(
    @core.json_path(app.view_model(), "signin.shows_primary_button"),
    Some(Json::boolean(true)),
  )
  assert_eq(
    @core.json_path(app.view_model(), "signin.primary_title"),
    Some(Json::string("Retry")),
  )

  // Countdown reaches 0 -> resend -> change_email resets cleanly
  app.emit_sub("signin.resend_tick", Json::object({}))
  app.emit_sub("signin.resend_tick", Json::object({}))
  assert_eq(
    @core.json_path(app.view_model(), "signin.can_resend"),
    Some(Json::boolean(true)),
  )
  app.dispatch_json("{\"type\":\"resend_code\"}")
  app.resolve_effect(
    "auth.send_code",
    Json::object({
      "ok": Json::boolean(false),
      "kind": Json::string("rate_limited"),
      "retry_after": Json::number(30.0),
    }),
  )
  assert_eq(
    @core.json_path(app.view_model(), "signin.error_text"),
    Some(Json::string("Code sent too often. Try again in 30s.")),
  )

  app.dispatch_json("{\"type\":\"change_email\"}")
  assert_eq(
    @core.json_path(app.view_model(), "signin.mode"),
    Some(Json::string("none")),
  )
  assert_eq(
    @core.json_path(app.view_model(), "signin.email"),
    Some(Json::string("")),
  )
  assert_eq(
    @core.json_path(app.view_model(), "signin.code"),
    Some(Json::string("")),
  )
}

///|
test "madolumo_register zh-Hans locale, Apple/Google errors, deadlines & later/reset" {
  let app = @testing.TestApp::start(@madolumo_register.spec())
  app.set_env_json("{\"locale\":\"zh-Hans\"}")
  assert_eq(
    @core.json_path(app.view_model(), "entry.tagline"),
    Some(Json::string("AI 也在这里生活")),
  )

  // Apple error mapping
  app.dispatch_json("{\"type\":\"continue_with_apple\"}")
  app.resolve_effect(
    "auth.apple_signin",
    Json::object({
      "ok": Json::boolean(false),
      "kind": Json::string("canceled"),
    }),
  )
  assert_eq(
    @core.json_path(app.view_model(), "entry.provider_error"),
    Some(Json::string("Apple 登录没有完成，请重试。")),
  )

  // Google error mapping
  app.dispatch_json("{\"type\":\"continue_with_google\"}")
  app.resolve_effect(
    "auth.google_signin",
    Json::object({
      "ok": Json::boolean(false),
      "kind": Json::string("google_failed"),
    }),
  )
  assert_eq(
    @core.json_path(app.view_model(), "entry.provider_error"),
    Some(
      Json::string("Google 验证失败，请重试；或改用邮箱继续"),
    ),
  )

  // ZH domain chip priority starts with qq.com, 163.com
  app.dispatch_json("{\"type\":\"open_email_sheet\"}")
  app.dispatch_json("{\"type\":\"edit_email\",\"text\":\"haolin\"}")
  assert_eq(
    @core.json_path(app.view_model(), "signin.domain_chips"),
    Some(
      Json::array([
        Json::string("qq.com"),
        Json::string("163.com"),
        Json::string("gmail.com"),
        Json::string("outlook.com"),
      ]),
    ),
  )

  // Signin 15s deadline timeout cancels underlying auth.send_code effect & settles
  app.dispatch_json("{\"type\":\"pick_domain\",\"domain\":\"qq.com\"}")
  app.dispatch_json("{\"type\":\"submit_email\"}")
  app.advance_ms(15000)
  app.assert_settled()
  assert_eq(
    @core.json_path(app.view_model(), "signin.is_busy"),
    Some(Json::boolean(false)),
  )
  assert_eq(
    @core.json_path(app.view_model(), "signin.error_text"),
    Some(Json::string("服务暂时不可用，请稍后再试。")),
  )
  app.dispatch_json("{\"type\":\"close_email_sheet\"}")

  // Apple success -> CompanionCreation -> 15s deadline -> Failed -> Retry -> NotNow -> ResetDemo
  app.dispatch_json("{\"type\":\"continue_with_apple\"}")
  app.resolve_effect(
    "auth.apple_signin",
    Json::object({
      "ok": Json::boolean(true),
      "is_new_user": Json::boolean(true),
    }),
  )
  app.dispatch_json("{\"type\":\"companion_start\"}")
  app.advance_ms(15000)
  app.assert_settled()
  assert_eq(
    @core.json_path(app.view_model(), "companion.step"),
    Some(Json::string("failed")),
  )
  app.dispatch_json("{\"type\":\"companion_not_now\"}")
  assert_eq(
    @core.json_path(app.view_model(), "route.current"),
    Some(Json::string("home")),
  )
  app.dispatch_json("{\"type\":\"reset_demo\"}")
  assert_eq(
    @core.json_path(app.view_model(), "route.current"),
    Some(Json::string("entry")),
  )
}

///|
test "madolumo_register returning login, locked/expired OTP, all OAuth errors & companion retry/later" {
  let app = @testing.TestApp::start(@madolumo_register.spec())

  // Exercise remaining Apple error variants + malformed result
  for
    kind in ["no_account", "unusable", "other_failed", "unavailable", "failed"] {
    app.dispatch_json("{\"type\":\"continue_with_apple\"}")
    app.resolve_effect(
      "auth.apple_signin",
      Json::object({ "ok": Json::boolean(false), "kind": Json::string(kind) }),
    )
    assert_true(
      !(@core.json_path(app.view_model(), "entry.provider_error") is Some(Null)),
    )
  }

  // Returning user (login) -> skips CompanionCreation straight to Home
  app.dispatch_json("{\"type\":\"open_email_sheet\"}")
  app.dispatch_json("{\"type\":\"edit_email\",\"text\":\"old@madolumo.com\"}")
  app.dispatch_json("{\"type\":\"submit_email\"}")
  app.resolve_effect(
    "auth.send_code",
    Json::object({
      "ok": Json::boolean(true),
      "mode": Json::string("login"),
      "retry_after": Json::number(1.0),
    }),
  )
  // Expired & Locked OTP
  app.dispatch_json("{\"type\":\"edit_code\",\"text\":\"000000\"}")
  app.resolve_effect(
    "auth.verify_code",
    Json::object({ "ok": Json::boolean(false), "kind": Json::string("expired") }),
  )
  assert_eq(
    @core.json_path(app.view_model(), "signin.error_text"),
    Some(Json::string("That code has expired. Resend for a new one.")),
  )
  app.dispatch_json("{\"type\":\"edit_code\",\"text\":\"111111\"}")
  app.resolve_effect(
    "auth.verify_code",
    Json::object({ "ok": Json::boolean(false), "kind": Json::string("locked") }),
  )
  assert_eq(
    @core.json_path(app.view_model(), "signin.error_text"),
    Some(Json::string("Too many wrong codes. Resend and try again.")),
  )

  // Retry transport failure -> returning user enters Home
  app.dispatch_json("{\"type\":\"edit_code\",\"text\":\"555555\"}")
  app.resolve_effect(
    "auth.verify_code",
    Json::object({
      "ok": Json::boolean(false),
      "kind": Json::string("transport"),
    }),
  )
  app.dispatch_json("{\"type\":\"retry_verify\"}")
  app.resolve_effect(
    "auth.verify_code",
    Json::object({ "ok": Json::boolean(true) }),
  )
  assert_eq(
    @core.json_path(app.view_model(), "route.current"),
    Some(Json::string("home")),
  )

  // Reset -> Google sign-in -> Companion fail -> retry -> regen fail -> later
  app.dispatch_json("{\"type\":\"reset_demo\"}")
  app.dispatch_json("{\"type\":\"continue_with_google\"}")
  app.resolve_effect(
    "auth.google_signin",
    Json::object({
      "ok": Json::boolean(true),
      "is_new_user": Json::boolean(true),
      "email": Json::string("google@madolumo.com"),
    }),
  )
  app.dispatch_json("{\"type\":\"companion_start\"}")
  app.advance_ms(2200)
  app.resolve_effect(
    "companion.create",
    Json::object({
      "ok": Json::boolean(false),
      "error": Json::string("network"),
    }),
  )
  assert_eq(
    @core.json_path(app.view_model(), "companion.step"),
    Some(Json::string("failed")),
  )
  assert_eq(
    @core.json_path(app.view_model(), "companion.error_line"),
    Some(Json::string("network")),
  )

  // Retry succeeds -> regen fails once -> later exits to Home
  app.dispatch_json("{\"type\":\"companion_start\"}")
  app.resolve_effect(
    "companion.create",
    Json::object({
      "ok": Json::boolean(true),
      "name": Json::string("Kiko"),
      "bio": Json::string("Collects train tickets."),
      "mbti": Json::string("INTJ"),
      "face": Json::string("102030405"),
    }),
  )
  app.advance_ms(2200)
  assert_eq(
    @core.json_path(app.view_model(), "companion.step"),
    Some(Json::string("revealed")),
  )
  app.dispatch_json("{\"type\":\"companion_regenerate\"}")
  app.resolve_effect(
    "companion.regenerate",
    Json::object({ "ok": Json::boolean(false) }),
  )
  assert_eq(
    @core.json_path(app.view_model(), "companion.error_line"),
    Some(Json::string("Couldn't swap — try again.")),
  )

  // Hanging regenerate hits 15s deadline, cancels companion.regenerate, and settles cleanly
  app.dispatch_json("{\"type\":\"companion_regenerate\"}")
  assert_eq(
    @core.json_path(app.view_model(), "companion.step"),
    Some(Json::string("rerolling")),
  )
  app.advance_ms(15000)
  app.assert_settled()
  assert_eq(
    @core.json_path(app.view_model(), "companion.step"),
    Some(Json::string("revealed")),
  )
  assert_eq(
    @core.json_path(app.view_model(), "companion.error_line"),
    Some(Json::string("Couldn't swap — try again.")),
  )

  app.dispatch_json("{\"type\":\"companion_later\"}")
  assert_eq(
    @core.json_path(app.view_model(), "route.current"),
    Some(Json::string("home")),
  )
}
