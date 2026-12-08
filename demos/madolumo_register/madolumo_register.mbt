///|
/// Pure MoonBit Application Core reproducing Madolumo's iOS registration and
/// companion creation flow (`EntryView` -> `SignInSheet` -> `CompanionCreationView`).
///
/// Zero UI framework or platform runtime assumptions live here: email syntax
/// validation, locale-aware domain chips, 6-digit OTP auto-submit, wrong-code
/// retention & try limits, keyed 15s network deadlines, 1s resend countdown,
/// 2.2s companion generation floor, and smooth cross-dissolve triggers all run
/// deterministically through `@core.Core`.

///|
#derive(Eq, Debug)
pub(all) enum RegisterRoute {
  Entry
  CompanionCreation
  Chat
  Home
}

///|
#derive(Eq, Debug)
pub(all) enum SignInMode {
  Login
  Register
}

///|
#derive(Eq, Debug)
pub(all) enum ProviderError {
  AppleCanceled
  AppleNoAccount
  AppleUnusable
  AppleOtherFailed
  AppleUnavailable
  AppleFailed
  GoogleFailed
  Custom(String)
}

///|
#derive(Eq, Debug)
pub(all) enum SignInError {
  EmailInvalid
  CodeWrong(Int32)
  CodeLocked
  CodeExpired
  RateLimited(Int32)
  RateLimitedSend(Int32)
  ServiceUnavailable
  Custom(String)
}

///|
#derive(Eq, Debug)
pub(all) enum CompanionError {
  ServiceUnavailable
  RegenFailed
  RegenLimit
  Custom(String)
}

///|
#derive(Eq, Debug)
pub(all) struct CompanionProfile {
  name : String
  bio : String
  mbti : String
  face : String
}

///|
#derive(Eq, Debug)
pub(all) enum CompanionStep {
  Confirm
  Generating(Int32)
  Failed
  Revealed
  Rerolling
}

///|
pub(all) struct RegisterModel {
  route : RegisterRoute
  surface_fade_seq : Int32
  sheet_open : Bool
  provider_busy : Bool
  provider_error : ProviderError?
  mode : SignInMode?
  email : String
  code : String
  signin_busy : Bool
  signin_error : SignInError?
  transport_failed : Bool
  resend_countdown : Int32
  error_haptic_seq : Int32
  signin_req_seq : Int32
  user_email : String?
  user_provider : String?
  companion_step : CompanionStep
  companion_attempt : Int32
  rerolls_left : Int32
  companion : CompanionProfile?
  companion_error : CompanionError?
  min_wait_done : Bool
  buffered_companion : CompanionProfile?
  buffered_error : CompanionError?
}

///|
pub(all) enum RegisterEvent {
  OpenEmailSheet
  CloseEmailSheet
  ContinueWithApple
  ContinueWithGoogle
  AppleAuthResult(Int32, Json)
  GoogleAuthResult(Int32, Json)
  EditEmail(String)
  PickDomain(String)
  SubmitEmail
  SendCodeResult(Int32, Json)
  EditCode(String)
  RetryVerify
  VerifyCodeResult(Int32, Json)
  ResendCode
  ResendTick
  ChangeEmail
  SigninDeadlineFired(Int32)
  CompanionStart
  CompanionMinWaitDone(Int32)
  CompanionDeadlineFired(Int32)
  CompanionCreateResult(Int32, Json)
  CompanionRegenerate
  CompanionRegenResult(Int32, Json)
  CompanionStartChat
  CompanionLater
  CompanionNotNow
  ResetDemo
}

///|
let resend_cooldown_default : Int32 = 60

///|
let signin_deadline_ms : Int32 = 15000

///|
let min_generate_ms : Int32 = 2200

///|
let generate_deadline_ms : Int32 = 15000

///|
let max_rerolls : Int32 = 2

///|
let signin_deadline_key : String = "signin.deadline"

///|
let companion_min_wait_key : String = "companion.min_wait"

///|
let companion_deadline_key : String = "companion.deadline"

///|
pub fn is_zh_locale(locale : String) -> Bool {
  let lower = locale.trim().to_lower()
  lower.has_prefix("zh")
}

///|
pub fn sanitize_otp_digits(raw : String) -> String {
  let out : Array[Char] = []
  for c in raw {
    if c >= '0' && c <= '9' {
      out.push(c)
      if out.length() >= 6 {
        break
      }
    }
  }
  String::from_array(out)
}

///|
pub fn is_email_shape_valid(raw : String) -> Bool {
  let trimmed = raw.trim()
  if trimmed == "" {
    return false
  }
  for c in trimmed {
    if c == ' ' || c == '\t' || c == '\n' || c == '\r' {
      return false
    }
  }
  let chars = trimmed.to_array()
  let mut at_idx = -1
  let mut at_count = 0
  for i, c in chars {
    if c == '@' {
      at_count = at_count + 1
      at_idx = i
    }
  }
  if at_count != 1 || at_idx <= 0 || at_idx >= chars.length() - 1 {
    return false
  }
  let mut dot_count = 0
  let mut prev_dot = false
  let mut last_dot_idx = -1
  for i = at_idx + 1; i < chars.length(); i = i + 1 {
    let c = chars[i]
    if c == '.' {
      // Domain cannot start with '.', end with '.', or contain '..'
      if i == at_idx + 1 || i == chars.length() - 1 || prev_dot {
        return false
      }
      dot_count = dot_count + 1
      last_dot_idx = i
      prev_dot = true
    } else {
      prev_dot = false
    }
  }
  dot_count >= 1 && last_dot_idx < chars.length() - 1
}

///|
pub fn email_local_part(raw : String) -> String {
  let trimmed = raw.trim()
  if trimmed == "" {
    return ""
  }
  for c in trimmed {
    if c == '@' || c == ' ' || c == '\t' || c == '\n' || c == '\r' {
      return ""
    }
  }
  trimmed.to_owned()
}

///|
pub fn domain_chips_for(
  mode : SignInMode?,
  email : String,
  locale : String,
) -> Array[String] {
  guard mode is None else { return [] }
  if email_local_part(email) == "" {
    return []
  }
  if is_zh_locale(locale) {
    ["qq.com", "163.com", "gmail.com", "outlook.com"]
  } else {
    ["gmail.com", "outlook.com", "icloud.com", "qq.com"]
  }
}

///|
fn fresh_model() -> RegisterModel {
  {
    route: Entry,
    surface_fade_seq: 0,
    sheet_open: false,
    provider_busy: false,
    provider_error: None,
    mode: None,
    email: "",
    code: "",
    signin_busy: false,
    signin_error: None,
    transport_failed: false,
    resend_countdown: 0,
    error_haptic_seq: 0,
    signin_req_seq: 0,
    user_email: None,
    user_provider: None,
    companion_step: Confirm,
    companion_attempt: 0,
    rerolls_left: max_rerolls,
    companion: None,
    companion_error: None,
    min_wait_done: false,
    buffered_companion: None,
    buffered_error: None,
  }
}

///|
pub fn register_init() -> @core.UpdateResult[RegisterModel, RegisterEvent] {
  @core.pure(fresh_model())
}

///|
fn json_str_or(
  obj : Map[String, Json],
  key : String,
  fallback : String,
) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => fallback
  }
}

///|
fn json_int_or(
  obj : Map[String, Json],
  key : String,
  fallback : Int32,
) -> Int32 {
  match obj.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => fallback
  }
}

///|
fn json_bool_or(obj : Map[String, Json], key : String, fallback : Bool) -> Bool {
  match obj.get(key) {
    Some(True) => true
    Some(False) => false
    _ => fallback
  }
}

///|
fn parse_provider_error(
  json : Json,
  default_err : ProviderError,
) -> ProviderError {
  guard json is Object(obj) else { return default_err }
  match obj.get("kind") {
    Some(String("canceled")) => AppleCanceled
    Some(String("no_account")) => AppleNoAccount
    Some(String("unusable")) => AppleUnusable
    Some(String("other_failed")) => AppleOtherFailed
    Some(String("unavailable")) => AppleUnavailable
    Some(String("failed")) => AppleFailed
    Some(String("google_failed")) => GoogleFailed
    Some(String(other)) if other != "" => Custom(other)
    _ =>
      match obj.get("error") {
        Some(String(msg)) if msg != "" => Custom(msg)
        _ => default_err
      }
  }
}

///|
fn parse_companion_profile(json : Json) -> CompanionProfile? {
  guard json is Object(obj) else { return None }
  let name = json_str_or(obj, "name", "")
  let bio = json_str_or(obj, "bio", "")
  let mbti = json_str_or(obj, "mbti", "")
  let face = json_str_or(obj, "face", "1a4d2c7e1")
  if name == "" {
    return None
  }
  Some({ name, bio, mbti, face, })
}

///|
fn dispatch_send_code(
  model : RegisterModel,
  clear_code~ : Bool,
) -> @core.UpdateResult[RegisterModel, RegisterEvent] {
  let req_seq = model.signin_req_seq + 1
  let trimmed = model.email.trim().to_owned()
  let next : RegisterModel = {
    ..model,
    code: if clear_code {
      ""
    } else {
      model.code
    },
    signin_busy: true,
    signin_error: None,
    transport_failed: false,
    signin_req_seq: req_seq,
  }
  let send_eff : @core.Effect[RegisterEvent] = @core.effect(
    "auth.send_code",
    Json::object({ "email": Json::string(trimmed) }),
    on_result=Some(fn(res) { Some(SendCodeResult(req_seq, res)) }),
  )
  let deadline_eff : @core.Effect[RegisterEvent] = @core.effect_debounce(
    signin_deadline_key,
    signin_deadline_ms,
    fn() { Some(SigninDeadlineFired(req_seq)) },
  )
  @core.with_effects(next, [send_eff, deadline_eff])
}

///|
fn dispatch_verify_code(
  model : RegisterModel,
) -> @core.UpdateResult[RegisterModel, RegisterEvent] {
  let req_seq = model.signin_req_seq + 1
  let trimmed = model.email.trim().to_owned()
  let mode_str = match model.mode {
    Some(Login) => "login"
    Some(Register) | None => "register"
  }
  let next : RegisterModel = {
    ..model,
    signin_busy: true,
    signin_error: None,
    transport_failed: false,
    signin_req_seq: req_seq,
  }
  let verify_eff : @core.Effect[RegisterEvent] = @core.effect(
    "auth.verify_code",
    Json::object({
      "email": Json::string(trimmed),
      "code": Json::string(model.code),
      "mode": Json::string(mode_str),
    }),
    on_result=Some(fn(res) { Some(VerifyCodeResult(req_seq, res)) }),
  )
  let deadline_eff : @core.Effect[RegisterEvent] = @core.effect_debounce(
    signin_deadline_key,
    signin_deadline_ms,
    fn() { Some(SigninDeadlineFired(req_seq)) },
  )
  @core.with_effects(next, [verify_eff, deadline_eff])
}

///|
fn settle_companion_generation(
  model : RegisterModel,
) -> @core.UpdateResult[RegisterModel, RegisterEvent] {
  if !model.min_wait_done {
    return @core.pure(model)
  }
  match model.buffered_companion {
    Some(profile) => {
      let next : RegisterModel = {
        ..model,
        companion_step: Revealed,
        companion: Some(profile),
        companion_error: None,
        buffered_companion: None,
        buffered_error: None,
      }
      @core.with_effects(next, [
        @core.effect_cancel_key(companion_deadline_key),
        @core.effect_haptic("light"),
      ])
    }
    None =>
      match model.buffered_error {
        Some(err) => {
          let next : RegisterModel = {
            ..model,
            companion_step: Failed,
            companion_error: Some(err),
            buffered_companion: None,
            buffered_error: None,
          }
          @core.with_effect(
            next,
            @core.effect_cancel_key(companion_deadline_key),
          )
        }
        None => @core.pure(model)
      }
  }
}

///|
fn enter_signed_in_route(
  model : RegisterModel,
  is_new_user : Bool,
  email : String?,
  provider : String,
) -> @core.UpdateResult[RegisterModel, RegisterEvent] {
  let next_route : RegisterRoute = if is_new_user {
    CompanionCreation
  } else {
    Home
  }
  let next : RegisterModel = {
    ..model,
    route: next_route,
    surface_fade_seq: model.surface_fade_seq + 1,
    sheet_open: false,
    provider_busy: false,
    provider_error: None,
    signin_busy: false,
    signin_error: None,
    transport_failed: false,
    resend_countdown: 0,
    user_email: email,
    user_provider: Some(provider),
    companion_step: Confirm,
    companion_attempt: 0,
    rerolls_left: max_rerolls,
    companion: None,
    companion_error: None,
    min_wait_done: false,
    buffered_companion: None,
    buffered_error: None,
  }
  @core.with_effects(next, [
    @core.effect_cancel_key(signin_deadline_key),
    @core.effect_haptic("success"),
  ])
}

///|
pub fn register_update(
  ev : RegisterEvent,
  model : RegisterModel,
) -> @core.UpdateResult[RegisterModel, RegisterEvent] {
  match ev {
    OpenEmailSheet =>
      if model.provider_busy {
        @core.pure(model)
      } else {
        @core.pure({
          ..model,
          sheet_open: true,
          provider_error: None,
          signin_error: None,
          transport_failed: false,
        })
      }
    CloseEmailSheet =>
      @core.with_effect(
        {
          ..model,
          sheet_open: false,
          mode: None,
          email: "",
          code: "",
          signin_busy: false,
          signin_error: None,
          transport_failed: false,
          resend_countdown: 0,
          signin_req_seq: model.signin_req_seq + 1,
        },
        @core.effect_cancel_key(signin_deadline_key),
      )
    ContinueWithApple =>
      if model.provider_busy {
        @core.pure(model)
      } else {
        let req_seq = model.signin_req_seq + 1
        let eff : @core.Effect[RegisterEvent] = @core.effect(
          "auth.apple_signin",
          Json::object({}),
          on_result=Some(fn(res) { Some(AppleAuthResult(req_seq, res)) }),
        )
        @core.with_effects(
          {
            ..model,
            provider_busy: true,
            provider_error: None,
            signin_req_seq: req_seq,
          },
          [eff, @core.effect_haptic("light")],
        )
      }
    ContinueWithGoogle =>
      if model.provider_busy {
        @core.pure(model)
      } else {
        let req_seq = model.signin_req_seq + 1
        let eff : @core.Effect[RegisterEvent] = @core.effect(
          "auth.google_signin",
          Json::object({}),
          on_result=Some(fn(res) { Some(GoogleAuthResult(req_seq, res)) }),
        )
        @core.with_effects(
          {
            ..model,
            provider_busy: true,
            provider_error: None,
            signin_req_seq: req_seq,
          },
          [eff, @core.effect_haptic("light")],
        )
      }
    AppleAuthResult(req_seq, res) => {
      if req_seq != model.signin_req_seq {
        return @core.pure(model)
      }
      if res is Object(obj) && json_bool_or(obj, "ok", false) {
        let is_new_user = json_bool_or(obj, "is_new_user", true)
        let email = match obj.get("email") {
          Some(String(s)) if s != "" => Some(s)
          _ => None
        }
        enter_signed_in_route(model, is_new_user, email, "apple")
      } else {
        let err = parse_provider_error(res, AppleFailed)
        @core.with_effect(
          {
            ..model,
            provider_busy: false,
            provider_error: Some(err),
            error_haptic_seq: model.error_haptic_seq + 1,
          },
          @core.effect_haptic("error"),
        )
      }
    }
    GoogleAuthResult(req_seq, res) => {
      if req_seq != model.signin_req_seq {
        return @core.pure(model)
      }
      if res is Object(obj) && json_bool_or(obj, "ok", false) {
        let is_new_user = json_bool_or(obj, "is_new_user", true)
        let email = match obj.get("email") {
          Some(String(s)) if s != "" => Some(s)
          _ => None
        }
        enter_signed_in_route(model, is_new_user, email, "google")
      } else {
        let err = parse_provider_error(res, GoogleFailed)
        @core.with_effect(
          {
            ..model,
            provider_busy: false,
            provider_error: Some(err),
            error_haptic_seq: model.error_haptic_seq + 1,
          },
          @core.effect_haptic("error"),
        )
      }
    }
    EditEmail(text) =>
      if model.signin_busy || model.mode is Some(_) {
        @core.pure(model)
      } else {
        @core.pure({
          ..model,
          email: text,
          signin_error: None,
          transport_failed: false,
        })
      }
    PickDomain(domain) => {
      if model.signin_busy || model.mode is Some(_) {
        return @core.pure(model)
      }
      let local_part = email_local_part(model.email)
      if local_part == "" {
        return @core.pure(model)
      }
      let clean_domain = if domain.has_prefix("@") {
        let chars = domain.to_array()
        String::from_array(chars[1:].to_owned())
      } else {
        domain
      }
      @core.with_effect(
        {
          ..model,
          email: local_part + "@" + clean_domain,
          signin_error: None,
          transport_failed: false,
        },
        @core.effect_haptic("light"),
      )
    }
    SubmitEmail => {
      if model.signin_busy || model.mode is Some(_) {
        return @core.pure(model)
      }
      if !is_email_shape_valid(model.email) {
        return @core.with_effect(
          {
            ..model,
            signin_error: Some(EmailInvalid),
            error_haptic_seq: model.error_haptic_seq + 1,
          },
          @core.effect_haptic("error"),
        )
      }
      dispatch_send_code(model, clear_code=true)
    }
    SendCodeResult(req_seq, res) => {
      if req_seq != model.signin_req_seq {
        return @core.pure(model)
      }
      guard res is Object(obj) else {
        return @core.with_effects(
          {
            ..model,
            signin_busy: false,
            signin_error: Some(ServiceUnavailable),
            error_haptic_seq: model.error_haptic_seq + 1,
          },
          [
            @core.effect_cancel_key(signin_deadline_key),
            @core.effect_haptic("error"),
          ],
        )
      }
      if json_bool_or(obj, "ok", false) {
        let mode : SignInMode = match obj.get("mode") {
          Some(String("login")) => Login
          _ => Register
        }
        let retry_after = json_int_or(
          obj, "retry_after", resend_cooldown_default,
        )
        let cooldown = if retry_after > 0 {
          retry_after
        } else {
          resend_cooldown_default
        }
        @core.with_effects(
          {
            ..model,
            mode: Some(mode),
            code: "",
            signin_busy: false,
            signin_error: None,
            transport_failed: false,
            resend_countdown: cooldown,
          },
          [
            @core.effect_cancel_key(signin_deadline_key),
            @core.effect_haptic("light"),
          ],
        )
      } else {
        let err : SignInError = match obj.get("kind") {
          Some(String("email_invalid")) => EmailInvalid
          Some(String("rate_limited")) => {
            let secs = json_int_or(obj, "retry_after", 30)
            if model.mode is Some(_) {
              RateLimitedSend(secs)
            } else {
              RateLimited(secs)
            }
          }
          Some(String("unavailable")) => ServiceUnavailable
          _ =>
            match obj.get("error") {
              Some(String(msg)) if msg != "" => Custom(msg)
              _ => ServiceUnavailable
            }
        }
        @core.with_effects(
          {
            ..model,
            signin_busy: false,
            signin_error: Some(err),
            error_haptic_seq: model.error_haptic_seq + 1,
          },
          [
            @core.effect_cancel_key(signin_deadline_key),
            @core.effect_haptic("error"),
          ],
        )
      }
    }
    EditCode(raw) => {
      if model.mode is None {
        return @core.pure(model)
      }
      let digits = sanitize_otp_digits(raw)
      if model.signin_busy {
        return @core.pure(model)
      }
      let updated : RegisterModel = {
        ..model,
        code: digits,
        signin_error: None,
        transport_failed: false,
      }
      if digits.length() == 6 {
        dispatch_verify_code(updated)
      } else {
        @core.pure(updated)
      }
    }
    RetryVerify =>
      if model.mode is Some(_) &&
        !model.signin_busy &&
        model.transport_failed &&
        model.code.length() == 6 {
        dispatch_verify_code(model)
      } else {
        @core.pure(model)
      }
    VerifyCodeResult(req_seq, res) => {
      if req_seq != model.signin_req_seq {
        return @core.pure(model)
      }
      guard res is Object(obj) else {
        return @core.with_effects(
          {
            ..model,
            signin_busy: false,
            transport_failed: true,
            signin_error: Some(ServiceUnavailable),
            error_haptic_seq: model.error_haptic_seq + 1,
          },
          [
            @core.effect_cancel_key(signin_deadline_key),
            @core.effect_haptic("error"),
          ],
        )
      }
      if json_bool_or(obj, "ok", false) {
        let default_new = match model.mode {
          Some(Login) => false
          Some(Register) | None => true
        }
        let is_new_user = json_bool_or(obj, "is_new_user", default_new)
        let trimmed = model.email.trim().to_owned()
        enter_signed_in_route(model, is_new_user, Some(trimmed), "email")
      } else {
        let kind = json_str_or(obj, "kind", "wrong")
        let mut is_transport = false
        let err : SignInError = match kind {
          "wrong" => {
            let remaining = json_int_or(obj, "remaining", 4)
            if remaining <= 0 {
              CodeLocked
            } else {
              CodeWrong(remaining)
            }
          }
          "locked" => CodeLocked
          "expired" => CodeExpired
          "rate_limited" => RateLimited(json_int_or(obj, "retry_after", 30))
          "transport" => {
            is_transport = true
            ServiceUnavailable
          }
          "unavailable" => {
            is_transport = true
            ServiceUnavailable
          }
          _ =>
            match obj.get("error") {
              Some(String(msg)) if msg != "" => Custom(msg)
              _ => ServiceUnavailable
            }
        }
        // Keep the 6 entered digits on failure (exact Madolumo behavior).
        @core.with_effects(
          {
            ..model,
            signin_busy: false,
            transport_failed: is_transport,
            signin_error: Some(err),
            error_haptic_seq: model.error_haptic_seq + 1,
          },
          [
            @core.effect_cancel_key(signin_deadline_key),
            @core.effect_haptic("error"),
          ],
        )
      }
    }
    ResendCode =>
      if model.mode is Some(_) &&
        !model.signin_busy &&
        model.resend_countdown == 0 {
        dispatch_send_code(model, clear_code=true)
      } else {
        @core.pure(model)
      }
    ResendTick =>
      if model.sheet_open && model.mode is Some(_) && model.resend_countdown > 0 {
        @core.pure({ ..model, resend_countdown: model.resend_countdown - 1, })
      } else {
        @core.pure(model)
      }
    ChangeEmail =>
      @core.with_effect(
        {
          ..model,
          mode: None,
          email: "",
          code: "",
          signin_busy: false,
          signin_error: None,
          transport_failed: false,
          resend_countdown: 0,
          signin_req_seq: model.signin_req_seq + 1,
        },
        @core.effect_cancel_key(signin_deadline_key),
      )
    SigninDeadlineFired(req_seq) => {
      if req_seq != model.signin_req_seq || !model.signin_busy {
        return @core.pure(model)
      }
      let next : RegisterModel = {
        ..model,
        signin_busy: false,
        transport_failed: model.mode is Some(_),
        signin_error: Some(ServiceUnavailable),
        error_haptic_seq: model.error_haptic_seq + 1,
        signin_req_seq: model.signin_req_seq + 1,
      }
      @core.with_effect(next, @core.effect_haptic("error"))
    }
    CompanionStart => {
      if !(model.companion_step is Confirm) && !(model.companion_step is Failed) {
        return @core.pure(model)
      }
      let attempt = model.companion_attempt + 1
      let next : RegisterModel = {
        ..model,
        companion_step: Generating(attempt),
        companion_attempt: attempt,
        companion_error: None,
        min_wait_done: false,
        buffered_companion: None,
        buffered_error: None,
      }
      let create_eff : @core.Effect[RegisterEvent] = @core.effect(
        "companion.create",
        Json::object({ "attempt": Json::number(attempt.to_double()) }),
        on_result=Some(fn(res) { Some(CompanionCreateResult(attempt, res)) }),
      )
      let min_wait_eff : @core.Effect[RegisterEvent] = @core.effect_debounce(
        companion_min_wait_key,
        min_generate_ms,
        fn() { Some(CompanionMinWaitDone(attempt)) },
      )
      let deadline_eff : @core.Effect[RegisterEvent] = @core.effect_debounce(
        companion_deadline_key,
        generate_deadline_ms,
        fn() { Some(CompanionDeadlineFired(attempt)) },
      )
      @core.with_effects(next, [
        create_eff,
        min_wait_eff,
        deadline_eff,
        @core.effect_haptic("light"),
      ])
    }
    CompanionMinWaitDone(attempt) => {
      if attempt != model.companion_attempt ||
        !(model.companion_step is Generating(_)) {
        return @core.pure(model)
      }
      settle_companion_generation({ ..model, min_wait_done: true, })
    }
    CompanionCreateResult(attempt, res) => {
      if attempt != model.companion_attempt ||
        !(model.companion_step is Generating(_)) {
        return @core.pure(model)
      }
      if res is Object(obj) && json_bool_or(obj, "ok", false) {
        match parse_companion_profile(res) {
          Some(profile) =>
            settle_companion_generation({
              ..model,
              buffered_companion: Some(profile),
              buffered_error: None,
            })
          None =>
            settle_companion_generation({
              ..model,
              buffered_companion: None,
              buffered_error: Some(ServiceUnavailable),
            })
        }
      } else {
        let err : CompanionError = match res {
          Object(obj) =>
            match obj.get("error") {
              Some(String(msg)) if msg != "" => Custom(msg)
              _ => ServiceUnavailable
            }
          _ => ServiceUnavailable
        }
        settle_companion_generation({
          ..model,
          buffered_companion: None,
          buffered_error: Some(err),
        })
      }
    }
    CompanionDeadlineFired(attempt) => {
      if attempt != model.companion_attempt ||
        !(model.companion_step is Generating(_)) {
        return @core.pure(model)
      }
      @core.with_effects(
        {
          ..model,
          companion_step: Failed,
          companion_error: Some(ServiceUnavailable),
          buffered_companion: None,
          buffered_error: None,
        },
        [
          @core.effect_cancel_key(companion_min_wait_key),
          @core.effect_haptic("error"),
        ],
      )
    }
    CompanionRegenerate => {
      if !(model.companion_step is Revealed) {
        return @core.pure(model)
      }
      if model.rerolls_left <= 0 {
        return @core.with_effect(
          { ..model, companion_error: Some(RegenLimit), },
          @core.effect_haptic("error"),
        )
      }
      let attempt = model.companion_attempt + 1
      let next : RegisterModel = {
        ..model,
        companion_step: Rerolling,
        companion_attempt: attempt,
        companion_error: None,
      }
      let regen_eff : @core.Effect[RegisterEvent] = @core.effect(
        "companion.regenerate",
        Json::object({
          "attempt": Json::number(attempt.to_double()),
          "rerolls_left": Json::number(model.rerolls_left.to_double()),
        }),
        on_result=Some(fn(res) { Some(CompanionRegenResult(attempt, res)) }),
      )
      @core.with_effects(next, [regen_eff, @core.effect_haptic("light")])
    }
    CompanionRegenResult(attempt, res) => {
      if attempt != model.companion_attempt ||
        !(model.companion_step is Rerolling) {
        return @core.pure(model)
      }
      if res is Object(obj) && json_bool_or(obj, "ok", false) {
        match parse_companion_profile(res) {
          Some(profile) => {
            let next_left = if model.rerolls_left > 0 {
              model.rerolls_left - 1
            } else {
              0
            }
            @core.with_effect(
              {
                ..model,
                companion_step: Revealed,
                companion: Some(profile),
                rerolls_left: next_left,
                companion_error: None,
              },
              @core.effect_haptic("light"),
            )
          }
          None =>
            @core.with_effect(
              {
                ..model,
                companion_step: Revealed,
                companion_error: Some(RegenFailed),
              },
              @core.effect_haptic("error"),
            )
        }
      } else {
        @core.with_effect(
          {
            ..model,
            companion_step: Revealed,
            companion_error: Some(RegenFailed),
          },
          @core.effect_haptic("error"),
        )
      }
    }
    CompanionStartChat =>
      @core.with_effects(
        { ..model, route: Chat, surface_fade_seq: model.surface_fade_seq + 1, },
        [
          @core.effect_cancel_key(companion_min_wait_key),
          @core.effect_cancel_key(companion_deadline_key),
        ],
      )
    CompanionLater | CompanionNotNow =>
      @core.with_effects(
        { ..model, route: Home, surface_fade_seq: model.surface_fade_seq + 1, },
        [
          @core.effect_cancel_key(companion_min_wait_key),
          @core.effect_cancel_key(companion_deadline_key),
        ],
      )
    ResetDemo =>
      @core.with_effects(fresh_model(), [
        @core.effect_cancel_key(signin_deadline_key),
        @core.effect_cancel_key(companion_min_wait_key),
        @core.effect_cancel_key(companion_deadline_key),
      ])
  }
}

///|
pub fn register_subscriptions(
  model : RegisterModel,
  _env : @core.Environment,
) -> Array[@core.Sub[RegisterEvent]] {
  if model.sheet_open && model.mode is Some(_) && model.resend_countdown > 0 {
    [@core.sub_interval("signin.resend_tick", 1000, fn(_) { Some(ResendTick) })]
  } else {
    []
  }
}

///|
fn route_name(route : RegisterRoute) -> String {
  match route {
    Entry => "entry"
    CompanionCreation => "companion_creation"
    Chat => "chat"
    Home => "home"
  }
}

///|
fn mode_name(mode : SignInMode?) -> String {
  match mode {
    None => "none"
    Some(Login) => "login"
    Some(Register) => "register"
  }
}

///|
fn step_name(step : CompanionStep) -> String {
  match step {
    Confirm => "confirm"
    Generating(_) => "generating"
    Failed => "failed"
    Revealed => "revealed"
    Rerolling => "rerolling"
  }
}

///|
fn render_provider_error(err : ProviderError, zh : Bool) -> String {
  match err {
    AppleCanceled =>
      if zh {
        "Apple 登录没有完成，请重试。"
      } else {
        "Apple sign-in didn't finish. Try again."
      }
    AppleNoAccount =>
      if zh {
        "请先在「设置」里登录 Apple ID，再试一次。"
      } else {
        "Sign in to your Apple ID in Settings, then try again."
      }
    AppleUnusable =>
      if zh {
        "这个 Apple ID 无法使用 Apple 登录，请改用邮箱或 Google。"
      } else {
        "Apple sign-in isn't available for this Apple ID. Use email or Google instead."
      }
    AppleOtherFailed =>
      if zh {
        "Apple 登录失败，请改用邮箱或 Google。"
      } else {
        "Apple sign-in failed. Use email or Google instead."
      }
    AppleUnavailable =>
      if zh {
        "Apple 登录暂不可用"
      } else {
        "Apple sign-in unavailable"
      }
    AppleFailed =>
      if zh {
        "Apple 验证失败，请重试；或改用邮箱继续"
      } else {
        "Apple sign-in failed — try again, or use email"
      }
    GoogleFailed =>
      if zh {
        "Google 验证失败，请重试；或改用邮箱继续"
      } else {
        "Google sign-in failed — try again, or use email"
      }
    Custom(msg) => msg
  }
}

///|
fn render_signin_error(err : SignInError, zh : Bool) -> String {
  match err {
    EmailInvalid =>
      if zh {
        "邮箱格式不对，检查一下。"
      } else {
        "That email doesn't look right. Check it."
      }
    CodeWrong(remaining) =>
      if remaining == 1 {
        if zh {
          "验证码不对，再错一次就要重新发送。"
        } else {
          "That code is wrong. One more miss and you'll need a new code."
        }
      } else if zh {
        "验证码不对，还可以试 \{remaining} 次。"
      } else {
        "That code is wrong. \{remaining} tries left."
      }
    CodeLocked =>
      if zh {
        "错误次数太多，重新发送后再试。"
      } else {
        "Too many wrong codes. Resend and try again."
      }
    CodeExpired =>
      if zh {
        "验证码过期了，重新发送一个。"
      } else {
        "That code has expired. Resend for a new one."
      }
    RateLimited(secs) =>
      if zh {
        "操作太频繁，\{secs} 秒后再试。"
      } else {
        "Too many requests. Try again in \{secs}s."
      }
    RateLimitedSend(secs) =>
      if zh {
        "验证码发得太频繁，\{secs} 秒后再试。"
      } else {
        "Code sent too often. Try again in \{secs}s."
      }
    ServiceUnavailable =>
      if zh {
        "服务暂时不可用，请稍后再试。"
      } else {
        "The service is unavailable. Try again later."
      }
    Custom(msg) => msg
  }
}

///|
fn render_companion_error(err : CompanionError, zh : Bool) -> String {
  match err {
    ServiceUnavailable =>
      if zh {
        "服务暂时不可用，请稍后再试。"
      } else {
        "The service is unavailable. Try again later."
      }
    RegenFailed =>
      if zh {
        "没换成，再试一次。"
      } else {
        "Couldn't swap — try again."
      }
    RegenLimit =>
      if zh {
        "没有可换的了。"
      } else {
        "No more swaps left."
      }
    Custom(msg) => msg
  }
}

///|
fn route_slice(model : RegisterModel) -> Json {
  Json::object({
    "current": Json::string(route_name(model.route)),
    "surface_fade_seq": Json::number(model.surface_fade_seq.to_double()),
  })
}

///|
fn entry_slice(model : RegisterModel, zh : Bool) -> Json {
  let err_json = match model.provider_error {
    Some(err) => Json::string(render_provider_error(err, zh))
    None => Json::null()
  }
  Json::object({
    "sheet_open": Json::boolean(model.sheet_open),
    "busy": Json::boolean(model.provider_busy),
    "provider_error": err_json,
    "tagline": Json::string(
      if zh {
        "AI 也在这里生活"
      } else {
        "AI lives here too"
      },
    ),
    "apple_title": Json::string(
      if zh {
        "通过 Apple 继续"
      } else {
        "Continue with Apple"
      },
    ),
    "google_title": Json::string(
      if zh {
        "用 Google 继续"
      } else {
        "Continue with Google"
      },
    ),
    "email_title": Json::string(
      if zh {
        "用邮箱继续"
      } else {
        "Continue with email"
      },
    ),
  })
}

///|
fn signin_slice(
  model : RegisterModel,
  env : @core.Environment,
  zh : Bool,
) -> Json {
  let email_trimmed = model.email.trim().to_owned()
  let email_ready = is_email_shape_valid(model.email)
  let chips = domain_chips_for(model.mode, model.email, env.locale)
  let title = match model.mode {
    None => if zh { "用邮箱继续" } else { "Continue with email" }
    Some(_) => if zh { "输入验证码" } else { "Enter your code" }
  }
  let caption = match model.mode {
    None =>
      if zh {
        "已有账号会直接登录；新邮箱会自动为你创建。"
      } else {
        "Signs you in — or creates an account if the email is new."
      }
    Some(_) =>
      if zh {
        "验证码已发送到 \{email_trimmed}"
      } else {
        "Code sent to \{email_trimmed}"
      }
  }
  let shows_primary = (model.mode is None && email_ready) ||
    (
      model.mode is Some(_) &&
      model.transport_failed &&
      model.code.length() == 6
    )
  let primary_title = match model.mode {
    None => if zh { "继续" } else { "Continue" }
    Some(_) => if zh { "重试" } else { "Retry" }
  }
  let resend_title = if model.resend_countdown > 0 {
    if zh {
      "重新发送（\{model.resend_countdown}s）"
    } else {
      "Resend (\{model.resend_countdown}s)"
    }
  } else if zh {
    "重新发送"
  } else {
    "Resend"
  }
  let err_json = match model.signin_error {
    Some(err) => Json::string(render_signin_error(err, zh))
    None => Json::null()
  }
  Json::object({
    "sheet_open": Json::boolean(model.sheet_open),
    "mode": Json::string(mode_name(model.mode)),
    "title": Json::string(title),
    "caption": Json::string(caption),
    "email": Json::string(model.email),
    "email_placeholder": Json::string(
      if zh {
        "输入邮箱"
      } else {
        "Your email"
      },
    ),
    "domain_chips": Json::array(chips.map(Json::string)),
    "email_ready": Json::boolean(email_ready),
    "code": Json::string(model.code),
    "is_busy": Json::boolean(model.signin_busy),
    "error_text": err_json,
    "transport_failed": Json::boolean(model.transport_failed),
    "shows_primary_button": Json::boolean(shows_primary),
    "primary_title": Json::string(primary_title),
    "resend_countdown": Json::number(model.resend_countdown.to_double()),
    "resend_title": Json::string(resend_title),
    "can_resend": Json::boolean(
      !model.signin_busy && model.resend_countdown == 0,
    ),
    "change_email_title": Json::string(
      if zh {
        "换邮箱"
      } else {
        "Change email"
      },
    ),
    "error_haptic_seq": Json::number(model.error_haptic_seq.to_double()),
  })
}

///|
fn companion_slice(model : RegisterModel, zh : Bool) -> Json {
  let title = match model.companion_step {
    Confirm => if zh { "去见你的小伙伴" } else { "Meet your companion" }
    Generating(_) =>
      if zh {
        "正在给 TA 起名字…"
      } else {
        "Naming your companion…"
      }
    Failed =>
      if zh {
        "这次它没能出来。"
      } else {
        "It didn't come through this time."
      }
    Revealed | Rerolling =>
      match model.companion {
        Some(c) => c.name
        None => ""
      }
  }
  let subtitle = match model.companion_step {
    Confirm =>
      if zh {
        "每个走进 Madolumo 的人，都会让一位小伙伴诞生——而这一位是因你而来。"
      } else {
        "Everyone who walks into Madolumo brings one into being — and this one is here because of you."
      }
    Generating(_) =>
      if zh {
        "名字、性格和长相一起来。"
      } else {
        "Name, personality and looks come together on their own."
      }
    Failed => ""
    Revealed | Rerolling =>
      match model.companion {
        Some(c) => c.bio
        None => ""
      }
  }
  let primary_title = match model.companion_step {
    Confirm => if zh { "去见它" } else { "Go meet them" }
    Generating(_) => ""
    Failed => if zh { "重试" } else { "Retry" }
    Revealed | Rerolling => if zh { "开始聊天" } else { "Start chatting" }
  }
  let regen_title = if model.companion_step is Rerolling {
    if zh {
      "正在换一位…"
    } else {
      "Swapping…"
    }
  } else if zh {
    "换一位（还剩 \{model.rerolls_left} 次）"
  } else {
    "Swap for a different one (\{model.rerolls_left} left)"
  }
  let secondary_title = match model.companion_step {
    Confirm | Failed => if zh { "先不了" } else { "Not now" }
    Generating(_) => ""
    Revealed | Rerolling => if zh { "待会儿再聊" } else { "Chat later" }
  }
  let companion_json = match model.companion {
    Some(c) =>
      Json::object({
        "name": Json::string(c.name),
        "bio": Json::string(c.bio),
        "mbti": Json::string(c.mbti),
        "face": Json::string(c.face),
      })
    None => Json::null()
  }
  let error_json = match model.companion_error {
    Some(err) => Json::string(render_companion_error(err, zh))
    None => Json::null()
  }
  Json::object({
    "step": Json::string(step_name(model.companion_step)),
    "title": Json::string(title),
    "subtitle": Json::string(subtitle),
    "error_line": error_json,
    "rerolls_left": Json::number(model.rerolls_left.to_double()),
    "is_busy": Json::boolean(
      model.companion_step is Generating(_) || model.companion_step is Rerolling,
    ),
    "companion": companion_json,
    "primary_title": Json::string(primary_title),
    "regen_title": Json::string(regen_title),
    "secondary_title": Json::string(secondary_title),
  })
}

///|
fn session_slice(
  model : RegisterModel,
  env : @core.Environment,
  zh : Bool,
) -> Json {
  let email_json = match model.user_email {
    Some(e) => Json::string(e)
    None => Json::null()
  }
  let provider_json = match model.user_provider {
    Some(p) => Json::string(p)
    None => Json::null()
  }
  Json::object({
    "signed_in": Json::boolean(!(model.route is Entry)),
    "email": email_json,
    "provider": provider_json,
    "language": Json::string(
      if zh {
        "zh"
      } else if env.locale == "" {
        "en"
      } else {
        env.locale
      },
    ),
  })
}

///|
pub fn register_view_slices(
  model : RegisterModel,
  env : @core.Environment,
) -> Map[String, Json] {
  let zh = is_zh_locale(env.locale)
  {
    "route": route_slice(model),
    "entry": entry_slice(model, zh),
    "signin": signin_slice(model, env, zh),
    "companion": companion_slice(model, zh),
    "session": session_slice(model, env, zh),
  }
}

///|
pub fn register_view_model(
  model : RegisterModel,
  env : @core.Environment,
) -> Json {
  let zh = is_zh_locale(env.locale)
  Json::object({
    "route": route_slice(model),
    "entry": entry_slice(model, zh),
    "signin": signin_slice(model, env, zh),
    "companion": companion_slice(model, zh),
    "session": session_slice(model, env, zh),
  })
}

///|
pub fn register_decode_event(json : Json) -> Result[RegisterEvent, String] {
  guard json is Object(obj) else { return Err("event must be a JSON object") }
  let kind = match obj.get("type") {
    Some(String(s)) => s
    _ => return Err("missing event type")
  }
  match kind {
    "open_email_sheet" => Ok(OpenEmailSheet)
    "close_email_sheet" => Ok(CloseEmailSheet)
    "continue_with_apple" => Ok(ContinueWithApple)
    "continue_with_google" => Ok(ContinueWithGoogle)
    "edit_email" =>
      match obj.get("text") {
        Some(String(text)) => Ok(EditEmail(text))
        _ => Err("edit_email requires text")
      }
    "pick_domain" =>
      match obj.get("domain") {
        Some(String(domain)) => Ok(PickDomain(domain))
        _ => Err("pick_domain requires domain")
      }
    "submit_email" => Ok(SubmitEmail)
    "edit_code" =>
      match obj.get("text") {
        Some(String(text)) => Ok(EditCode(text))
        _ => Err("edit_code requires text")
      }
    "retry_verify" => Ok(RetryVerify)
    "resend_code" => Ok(ResendCode)
    "change_email" => Ok(ChangeEmail)
    "companion_start" => Ok(CompanionStart)
    "companion_regenerate" => Ok(CompanionRegenerate)
    "companion_start_chat" => Ok(CompanionStartChat)
    "companion_later" => Ok(CompanionLater)
    "companion_not_now" => Ok(CompanionNotNow)
    "reset_demo" => Ok(ResetDemo)
    other => Err("unknown register event: " + other)
  }
}

///|
pub fn spec() -> @core.AppSpec[RegisterModel, RegisterEvent] {
  @core.AppSpec::new(
    init=register_init,
    update=register_update,
    view_model=register_view_model,
    decode_event=register_decode_event,
    subscriptions=register_subscriptions,
    view_slices=register_view_slices,
  )
}

///|
pub fn register() -> Unit {
  ignore(@bridge.register(spec()))
}
