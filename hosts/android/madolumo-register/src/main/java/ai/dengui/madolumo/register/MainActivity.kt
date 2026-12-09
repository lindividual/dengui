package ai.dengui.madolumo.register

import android.content.Context
import android.content.res.Configuration
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.platform.LocalView
import androidx.core.view.WindowCompat
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.WarningAmber
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import ai.dengui.android.DebugServer
import ai.dengui.android.DengCore
import ai.dengui.android.EffectRuntime
import ai.dengui.android.SubscriptionRuntime
import ai.dengui.generated.CompanionSlice
import ai.dengui.generated.CompanionStep
import ai.dengui.generated.EntrySlice
import ai.dengui.generated.MadolumoRegisterEvent
import ai.dengui.generated.MadolumoRegisterViewModel
import ai.dengui.generated.RegisterRoute
import ai.dengui.generated.RouteSlice
import ai.dengui.generated.SessionSlice
import ai.dengui.generated.SignInMode
import ai.dengui.generated.SignInSlice
import kotlinx.coroutines.delay
import org.json.JSONObject
import java.util.Locale
import java.util.concurrent.CountDownLatch
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.random.Random

private val EmptyRouteSlice = RouteSlice(current = RegisterRoute.Entry, surfaceFadeSeq = 0)
private val EmptyEntrySlice = EntrySlice(
  sheetOpen = false,
  busy = false,
  providerError = null,
  tagline = "AI lives here too",
  appleTitle = "Continue with Apple",
  googleTitle = "Continue with Google",
  emailTitle = "Continue with email",
)
private val EmptySignInSlice = SignInSlice(
  sheetOpen = false,
  mode = SignInMode.None,
  title = "Continue with email",
  caption = "Signs you in — or creates an account if the email is new.",
  email = "",
  emailPlaceholder = "Your email",
  domainChips = emptyList(),
  emailReady = false,
  code = "",
  isBusy = false,
  errorText = null,
  transportFailed = false,
  showsPrimaryButton = false,
  primaryTitle = "Continue",
  resendCountdown = 0,
  resendTitle = "Resend",
  canResend = false,
  changeEmailTitle = "Change email",
  errorHapticSeq = 0,
)
private val EmptyCompanionSlice = CompanionSlice(
  step = CompanionStep.Confirm,
  title = "Meet your companion",
  subtitle = "Everyone who walks into Madolumo brings one into being — and this one is here because of you.",
  errorLine = null,
  rerollsLeft = 2,
  isBusy = false,
  companion = null,
  primaryTitle = "Go meet them",
  regenTitle = "Swap for a different one (2 left)",
  secondaryTitle = "Not now",
)
private val EmptySessionSlice = SessionSlice(
  signedIn = false,
  email = null,
  provider = null,
  language = "en",
)
private val EmptyRootViewModel = MadolumoRegisterViewModel(
  route = EmptyRouteSlice,
  entry = EmptyEntrySlice,
  signin = EmptySignInSlice,
  companion = EmptyCompanionSlice,
  session = EmptySessionSlice,
)

private class MockBackendState {
  private val triesByEmail = HashMap<String, Int>()
  private var personaCursor = 0

  private val personasEn = listOf(
    listOf("Mori", "Collects late-night streetlights and quiet synth chords.", "INFP", "14c9e20a7"),
    listOf("Sora", "Draws tiny constellations on fogged-up cafe windows.", "ENFP", "1b83d419f"),
    listOf("Lumi", "Remembers every half-hummed melody from rainy afternoons.", "ISFP", "17f10a3b2"),
    listOf("Ren", "Turns overheard subway fragments into short midnight postcards.", "INTJ", "1e249c518"),
  )

  private val personasZh = listOf(
    listOf("森野", "习惯在深夜收集路灯微光与轻柔的合成器旋律。", "INFP", "14c9e20a7"),
    listOf("澄空", "喜欢在起雾的咖啡馆玻璃窗上画小小的星座。", "ENFP", "1b83d419f"),
    listOf("星璃", "记得每一个下雨午后被轻轻哼起过的半段旋律。", "ISFP", "17f10a3b2"),
    listOf("凛", "会把地铁站听到的零碎对话写成深夜明信片。", "INTJ", "1e249c518"),
  )

  @Synchronized
  fun sendCode(email: String): JSONObject {
    val lower = email.lowercase(Locale.US)
    if (lower.startsWith("limit@")) {
      return JSONObject()
        .put("ok", false)
        .put("kind", "rate_limited")
        .put("retry_after", 30)
    }
    triesByEmail[lower] = 5
    return JSONObject()
      .put("ok", true)
      .put("mode", if (lower.startsWith("returning@")) "login" else "register")
      .put("retry_after", 60)
  }

  @Synchronized
  fun verifyCode(email: String, code: String, mode: String): JSONObject {
    val lower = email.lowercase(Locale.US)
    if (code == "000000") {
      return JSONObject().put("ok", false).put("kind", "expired")
    }
    if (code == "555555") {
      return JSONObject().put("ok", false).put("kind", "transport")
    }
    if (code == "123456") {
      triesByEmail.remove(lower)
      return JSONObject()
        .put("ok", true)
        .put("is_new_user", mode != "login")
    }
    val current = triesByEmail[lower] ?: 5
    val remaining = (current - 1).coerceAtLeast(0)
    triesByEmail[lower] = remaining
    if (remaining == 0) {
      return JSONObject().put("ok", false).put("kind", "locked")
    }
    return JSONObject()
      .put("ok", false)
      .put("kind", "wrong")
      .put("remaining", remaining)
  }

  @Synchronized
  fun nextPersona(zh: Boolean): JSONObject {
    val pool = if (zh) personasZh else personasEn
    val item = pool[personaCursor % pool.size]
    personaCursor += 1
    return JSONObject()
      .put("ok", true)
      .put("name", item[0])
      .put("bio", item[1])
      .put("mbti", item[2])
      .put("face", item[3])
  }
}

private object RegisterCoreHolder {
  private val lock = Any()
  @Volatile private var core: DengCore<MadolumoRegisterViewModel>? = null
  private val debugStarted = AtomicBoolean(false)

  fun obtain(context: Context): DengCore<MadolumoRegisterViewModel> {
    core?.let { return it }
    return synchronized(lock) {
      core ?: run {
        val effectRuntime = EffectRuntime(context.applicationContext)
        registerHandlers(effectRuntime)
        val subRuntime = SubscriptionRuntime(context.applicationContext, effectRuntime)
        val created = DengCore(
          initial = EmptyRootViewModel,
          decodeViewModel = { MadolumoRegisterViewModel.fromJson(it) },
          effectRuntime = effectRuntime,
          subscriptionRuntime = subRuntime,
        )
        created.start()
        if (BuildConfig.DEBUG && debugStarted.compareAndSet(false, true)) {
          val mainHandler = Handler(Looper.getMainLooper())
          DebugServer.startIfEnabled(enabled = true, port = 9230) { line ->
            if (Looper.myLooper() == Looper.getMainLooper()) {
              created.handleDebugCommand(line)
            } else {
              var out = "{\"ok\":false,\"error\":\"main thread sync aborted\"}"
              val latch = CountDownLatch(1)
              mainHandler.post {
                out = created.handleDebugCommand(line)
                latch.countDown()
              }
              latch.await()
              out
            }
          }
        }
        core = created
        created
      }
    }
  }

  private fun registerHandlers(runtime: EffectRuntime) {
    val backend = MockBackendState()
    runtime.register("auth.apple_signin") {
      delay(280)
      JSONObject()
        .put("ok", true)
        .put("is_new_user", true)
        .put("email", "apple.user@privaterelay.appleid.com")
    }
    runtime.register("auth.google_signin") {
      delay(280)
      JSONObject()
        .put("ok", true)
        .put("is_new_user", true)
        .put("email", "haolin@gmail.com")
    }
    runtime.register("auth.send_code") { payload ->
      delay(260)
      backend.sendCode(payload.optString("email", ""))
    }
    runtime.register("auth.verify_code") { payload ->
      delay(240)
      backend.verifyCode(
        email = payload.optString("email", ""),
        code = payload.optString("code", ""),
        mode = payload.optString("mode", "register"),
      )
    }
    runtime.register("companion.create") {
      delay(450)
      val zh = Locale.getDefault().language.startsWith("zh")
      backend.nextPersona(zh)
    }
    runtime.register("companion.regenerate") {
      delay(480)
      val zh = Locale.getDefault().language.startsWith("zh")
      backend.nextPersona(zh)
    }
  }
}

class MainActivity : ComponentActivity() {
  private lateinit var core: DengCore<MadolumoRegisterViewModel>

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    enableEdgeToEdge(
      statusBarStyle = SystemBarStyle.auto(
        android.graphics.Color.TRANSPARENT,
        android.graphics.Color.TRANSPARENT,
      ),
      navigationBarStyle = SystemBarStyle.auto(
        android.graphics.Color.TRANSPARENT,
        android.graphics.Color.TRANSPARENT,
      ),
    )
    core = RegisterCoreHolder.obtain(applicationContext)
    pushEnvironment(lifecycle = "active")
    setContent {
      MaterialTheme {
        MadolumoRegisterRoot(core)
      }
    }
  }

  override fun onResume() {
    super.onResume()
    pushEnvironment(lifecycle = "active")
  }

  override fun onPause() {
    pushEnvironment(lifecycle = "background")
    super.onPause()
  }

  override fun onConfigurationChanged(newConfig: Configuration) {
    super.onConfigurationChanged(newConfig)
    pushEnvironment(lifecycle = "active")
  }

  private fun pushEnvironment(lifecycle: String) {
    val metrics = resources.displayMetrics
    val widthDp = metrics.widthPixels.toDouble() / metrics.density.toDouble()
    val heightDp = metrics.heightPixels.toDouble() / metrics.density.toDouble()
    core.setEnvironment(
      JSONObject()
        .put("os", "android")
        .put("host", "compose")
        .put("viewport_width", widthDp)
        .put("viewport_height", heightDp)
        .put("scale", metrics.density.toDouble())
        .put("lifecycle", lifecycle)
        .put("locale", Locale.getDefault().toLanguageTag()),
    )
  }
}

@Composable
private fun MadolumoRegisterRoot(core: DengCore<MadolumoRegisterViewModel>) {
  val rawRoute by core.sliceFlow("route").collectAsState()
  val rawEntry by core.sliceFlow("entry").collectAsState()
  val rawSignin by core.sliceFlow("signin").collectAsState()
  val rawCompanion by core.sliceFlow("companion").collectAsState()
  val rawSession by core.sliceFlow("session").collectAsState()

  val route = remember(rawRoute) {
    (rawRoute as? JSONObject)?.let { RouteSlice.fromJson(it) } ?: EmptyRouteSlice
  }
  val entry = remember(rawEntry) {
    (rawEntry as? JSONObject)?.let { EntrySlice.fromJson(it) } ?: EmptyEntrySlice
  }
  val view = LocalView.current
  val isDarkSurface = route.current == RegisterRoute.Entry && !entry.sheetOpen
  DisposableEffect(view, isDarkSurface) {
    val window = (view.context as? ComponentActivity)?.window
    if (window != null) {
      val controller = WindowCompat.getInsetsController(window, view)
      controller.isAppearanceLightStatusBars = !isDarkSurface
      controller.isAppearanceLightNavigationBars = !isDarkSurface
    }
    onDispose {}
  }
  val signin = remember(rawSignin) {
    (rawSignin as? JSONObject)?.let { SignInSlice.fromJson(it) } ?: EmptySignInSlice
  }
  val companion = remember(rawCompanion) {
    (rawCompanion as? JSONObject)?.let { CompanionSlice.fromJson(it) } ?: EmptyCompanionSlice
  }
  val session = remember(rawSession) {
    (rawSession as? JSONObject)?.let { SessionSlice.fromJson(it) } ?: EmptySessionSlice
  }

  Crossfade(
    targetState = route.current,
    animationSpec = tween(durationMillis = 500),
    label = "surface_fade",
  ) { currentRoute ->
    when (currentRoute) {
      RegisterRoute.Entry -> EntryScreen(
        entry = entry,
        signin = signin,
        dispatch = { core.dispatch(it.toJson()) },
      )
      RegisterRoute.CompanionCreation -> CompanionCreationScreen(
        companion = companion,
        dispatch = { core.dispatch(it.toJson()) },
      )
      RegisterRoute.Chat, RegisterRoute.Home -> FinishedScreen(
        route = currentRoute,
        companion = companion,
        session = session,
        dispatch = { core.dispatch(it.toJson()) },
      )
    }
  }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun EntryScreen(
  entry: EntrySlice,
  signin: SignInSlice,
  dispatch: (MadolumoRegisterEvent) -> Unit,
) {
  BoxWithConstraints(
    modifier = Modifier
      .fillMaxSize()
      .background(MadolumoTokens.nightPanel),
  ) {
    val stage = maxHeight
    val band = maxOf(240.dp, stage * 0.72f)

    Column(modifier = Modifier.fillMaxSize()) {
      CityBand(height = band)
      Box(
        modifier = Modifier
          .fillMaxWidth()
          .weight(1f)
          .background(MadolumoTokens.nightPanel),
      )
    }

    Column(
      horizontalAlignment = Alignment.CenterHorizontally,
      modifier = Modifier
        .fillMaxSize()
        .statusBarsPadding()
        .navigationBarsPadding()
        .padding(horizontal = 24.dp, vertical = 24.dp),
    ) {
      Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier.padding(top = stage * 0.17f),
      ) {
        LogoLockup(width = 210.dp)
        Spacer(modifier = Modifier.height(10.dp))
        Text(
          text = entry.tagline,
          color = MadolumoTokens.inkSecondaryDark,
          fontSize = 17.sp,
          fontWeight = FontWeight.Medium,
          textAlign = TextAlign.Center,
        )
      }

      Spacer(modifier = Modifier.weight(1f))

      Column(
        verticalArrangement = Arrangement.spacedBy(12.dp),
        modifier = Modifier
          .widthIn(max = 420.dp)
          .fillMaxWidth()
          .alpha(if (entry.busy) 0.65f else 1f),
      ) {
        ProviderButton(
          title = entry.appleTitle,
          mark = ProviderMark.Apple,
          tint = null,
          enabled = !entry.busy,
          onClick = { dispatch(MadolumoRegisterEvent.ContinueWithApple) },
        )
        ProviderButton(
          title = entry.googleTitle,
          mark = ProviderMark.Google,
          tint = null,
          enabled = !entry.busy,
          onClick = { dispatch(MadolumoRegisterEvent.ContinueWithGoogle) },
        )
        ProviderButton(
          title = entry.emailTitle,
          mark = ProviderMark.Envelope,
          tint = MadolumoTokens.brandPrimaryDark.copy(alpha = 0.36f),
          enabled = !entry.busy,
          onClick = { dispatch(MadolumoRegisterEvent.OpenEmailSheet) },
        )
      }

      if (entry.providerError != null) {
        Text(
          text = entry.providerError!!,
          color = MadolumoTokens.inkSecondaryDark,
          fontSize = 13.sp,
          textAlign = TextAlign.Center,
          modifier = Modifier
            .widthIn(max = 420.dp)
            .padding(top = 12.dp),
        )
      }
    }

    if (entry.sheetOpen) {
      val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
      ModalBottomSheet(
        onDismissRequest = { dispatch(MadolumoRegisterEvent.CloseEmailSheet) },
        sheetState = sheetState,
        containerColor = MadolumoTokens.lightSheet,
        contentColor = MadolumoTokens.inkPrimaryLight,
        shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
      ) {
        SignInSheetContent(
          signin = signin,
          dispatch = dispatch,
        )
      }
    }
  }
}

@Composable
private fun SignInSheetContent(
  signin: SignInSlice,
  dispatch: (MadolumoRegisterEvent) -> Unit,
) {
  val isCodeStep = signin.mode != SignInMode.None
  val haptic = LocalHapticFeedback.current
  var lastHapticSeq by remember { mutableIntStateOf(signin.errorHapticSeq) }
  LaunchedEffect(signin.errorHapticSeq) {
    if (signin.errorHapticSeq != lastHapticSeq) {
      lastHapticSeq = signin.errorHapticSeq
      haptic.performHapticFeedback(HapticFeedbackType.LongPress)
    }
  }

  Column(
    modifier = Modifier
      .fillMaxSize()
      .imePadding()
      .navigationBarsPadding(),
  ) {
    // Top-right close pill matching SignInSheet toolbar xmark
    Row(
      modifier = Modifier
        .fillMaxWidth()
        .padding(horizontal = 16.dp, vertical = 2.dp),
      horizontalArrangement = Arrangement.End,
    ) {
      Surface(
        shape = CircleShape,
        color = MadolumoTokens.lightField,
        modifier = Modifier.size(36.dp),
      ) {
        IconButton(onClick = { dispatch(MadolumoRegisterEvent.CloseEmailSheet) }) {
          Icon(
            imageVector = Icons.Rounded.Close,
            contentDescription = "Close",
            tint = MadolumoTokens.brandPrimaryLight,
            modifier = Modifier.size(20.dp),
          )
        }
      }
    }

    Column(
      modifier = Modifier
        .fillMaxWidth()
        .weight(1f)
        .padding(horizontal = 20.dp),
    ) {
      Spacer(modifier = Modifier.height(6.dp))
      Text(
        text = signin.title,
        fontSize = 32.sp,
        fontWeight = FontWeight.Bold,
        color = MadolumoTokens.inkPrimaryLight,
        letterSpacing = (-0.4).sp,
      )
      Spacer(modifier = Modifier.height(10.dp))

      if (!isCodeStep) {
        if (signin.errorText != null) {
          ErrorRow(signin.errorText!!)
        } else {
          Text(
            text = signin.caption,
            fontSize = 13.sp,
            color = MadolumoTokens.inkSecondaryLight,
          )
        }
        Spacer(modifier = Modifier.height(12.dp))
        CapsuleEmailField(
          value = signin.email,
          placeholder = signin.emailPlaceholder,
          onValueChange = { dispatch(MadolumoRegisterEvent.EditEmail(it)) },
          onSubmit = { dispatch(MadolumoRegisterEvent.SubmitEmail) },
        )
      } else {
        when {
          signin.isBusy -> CircularProgressIndicator(
            modifier = Modifier.size(18.dp),
            strokeWidth = 2.dp,
            color = MadolumoTokens.brandPrimaryLight,
          )
          signin.errorText != null -> ErrorRow(signin.errorText!!)
          else -> Text(
            text = signin.caption,
            fontSize = 13.sp,
            color = MadolumoTokens.inkSecondaryLight,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
          )
        }

        Spacer(modifier = Modifier.height(12.dp))
        SixBoxOtpEntry(
          code = signin.code,
          onCodeChange = { dispatch(MadolumoRegisterEvent.EditCode(it)) },
        )

        Spacer(modifier = Modifier.height(16.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(24.dp)) {
          Text(
            text = signin.resendTitle,
            fontSize = 13.sp,
            color = if (signin.canResend) MadolumoTokens.brandPrimaryLight else MadolumoTokens.inkTertiaryLight,
            modifier = Modifier.clickable(enabled = signin.canResend) {
              dispatch(MadolumoRegisterEvent.ResendCode)
            },
          )
          Text(
            text = signin.changeEmailTitle,
            fontSize = 13.sp,
            color = MadolumoTokens.inkSecondaryLight,
            modifier = Modifier.clickable {
              dispatch(MadolumoRegisterEvent.ChangeEmail)
            },
          )
        }
      }
    }

    // Bottom sticky chips + prominent brand-green Continue / Retry button
    Column(modifier = Modifier.padding(bottom = 16.dp)) {
      if (!isCodeStep && signin.domainChips.isNotEmpty()) {
        Row(
          horizontalArrangement = Arrangement.spacedBy(8.dp),
          modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = 20.dp, vertical = 4.dp),
        ) {
          for (domain in signin.domainChips) {
            Surface(
              shape = CircleShape,
              color = MadolumoTokens.lightField,
              modifier = Modifier
                .clip(CircleShape)
                .clickable { dispatch(MadolumoRegisterEvent.PickDomain(domain)) },
            ) {
              Text(
                text = "@$domain",
                fontSize = 13.sp,
                color = MadolumoTokens.inkSecondaryLight,
                modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
              )
            }
          }
        }
      }

      AnimatedVisibility(
        visible = signin.showsPrimaryButton,
        enter = fadeIn(tween(220)) + slideInVertically(
          animationSpec = spring(dampingRatio = 0.72f, stiffness = Spring.StiffnessMediumLow),
          initialOffsetY = { it / 2 },
        ),
        exit = fadeOut(tween(150)),
      ) {
        val disabled = signin.isBusy || (if (isCodeStep) !signin.transportFailed else !signin.emailReady)
        Button(
          onClick = {
            dispatch(if (isCodeStep) MadolumoRegisterEvent.RetryVerify else MadolumoRegisterEvent.SubmitEmail)
          },
          enabled = !disabled,
          shape = CircleShape,
          colors = ButtonDefaults.buttonColors(
            containerColor = MadolumoTokens.brandPrimaryLight,
            contentColor = Color.White,
          ),
          modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp, vertical = 8.dp)
            .height(52.dp),
        ) {
          if (signin.isBusy) {
            CircularProgressIndicator(
              modifier = Modifier.size(18.dp),
              strokeWidth = 2.dp,
              color = Color.White,
            )
          } else {
            Text(
              text = signin.primaryTitle,
              fontSize = 16.sp,
              fontWeight = FontWeight.SemiBold,
            )
          }
        }
      }
    }
  }
}

@Composable
private fun ErrorRow(text: String) {
  Row(
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.spacedBy(6.dp),
  ) {
    Icon(
      imageVector = Icons.Rounded.WarningAmber,
      contentDescription = null,
      tint = MadolumoTokens.danger,
      modifier = Modifier.size(15.dp),
    )
    Text(
      text = text,
      fontSize = 13.sp,
      color = MadolumoTokens.danger,
    )
  }
}

@Composable
private fun CapsuleEmailField(
  value: String,
  placeholder: String,
  onValueChange: (String) -> Unit,
  onSubmit: () -> Unit,
) {
  BasicTextField(
    value = value,
    onValueChange = onValueChange,
    singleLine = true,
    cursorBrush = SolidColor(MadolumoTokens.brandPrimaryLight),
    textStyle = TextStyle(
      fontSize = 17.sp,
      color = MadolumoTokens.inkPrimaryLight,
    ),
    keyboardOptions = KeyboardOptions(
      keyboardType = KeyboardType.Email,
      imeAction = ImeAction.Done,
    ),
    keyboardActions = KeyboardActions(onDone = { onSubmit() }),
    decorationBox = { inner ->
      Box(
        contentAlignment = Alignment.CenterStart,
        modifier = Modifier
          .fillMaxWidth()
          .height(56.dp)
          .clip(CircleShape)
          .background(MadolumoTokens.lightField)
          .padding(horizontal = 18.dp),
      ) {
        if (value.isEmpty()) {
          Text(
            text = placeholder,
            fontSize = 17.sp,
            color = MadolumoTokens.inkTertiaryLight,
          )
        }
        inner()
      }
    },
  )
}

@Composable
private fun SixBoxOtpEntry(
  code: String,
  onCodeChange: (String) -> Unit,
) {
  Box(modifier = Modifier.fillMaxWidth()) {
    Row(
      horizontalArrangement = Arrangement.spacedBy(8.dp),
      modifier = Modifier.fillMaxWidth(),
    ) {
      val activeSlot = minOf(code.length, 5)
      for (index in 0 until 6) {
        val ch = code.getOrNull(index)?.toString() ?: ""
        val isActive = index == activeSlot
        Box(
          contentAlignment = Alignment.Center,
          modifier = Modifier
            .weight(1f)
            .height(56.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(MadolumoTokens.lightField)
            .border(
              width = if (isActive) 2.dp else 1.dp,
              color = if (isActive) MadolumoTokens.brandPrimaryLight else MadolumoTokens.lightSeparator,
              shape = RoundedCornerShape(12.dp),
            ),
        ) {
          Text(
            text = ch,
            fontSize = 26.sp,
            fontWeight = FontWeight.SemiBold,
            color = MadolumoTokens.inkPrimaryLight,
          )
        }
      }
    }

    // Transparent BasicTextField overlay handling system keyboard & paste
    BasicTextField(
      value = code,
      onValueChange = onCodeChange,
      keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword),
      textStyle = TextStyle(color = Color.Transparent),
      cursorBrush = SolidColor(Color.Transparent),
      modifier = Modifier
        .matchParentSize()
        .alpha(0.01f),
    )
  }
}

@Composable
private fun CompanionCreationScreen(
  companion: CompanionSlice,
  dispatch: (MadolumoRegisterEvent) -> Unit,
) {
  val driftMoods = remember { listOf("curieux", "heureux", "surpris", "timide") }
  var rollingFace by remember { mutableStateOf("19f3b1204") }
  var moodIdx by remember { mutableIntStateOf(0) }

  LaunchedEffect(companion.step) {
    when (companion.step) {
      CompanionStep.Generating -> {
        while (true) {
          delay(240)
          rollingFace = "1" + Random.nextInt().toUInt().toString(16).padStart(8, '0').take(8)
        }
      }
      CompanionStep.Confirm, CompanionStep.Failed -> {
        while (true) {
          delay(3000)
          rollingFace = "1" + Random.nextInt().toUInt().toString(16).padStart(8, '0').take(8)
          moodIdx += 1
        }
      }
      else -> Unit
    }
  }

  val showingCompanion = companion.step == CompanionStep.Revealed || companion.step == CompanionStep.Rerolling
  val activeFace = if (showingCompanion) companion.companion?.face ?: rollingFace else rollingFace
  val mood = when (companion.step) {
    CompanionStep.Generating -> "neutre"
    CompanionStep.Revealed, CompanionStep.Rerolling -> "heureux"
    else -> driftMoods[moodIdx % driftMoods.size]
  }

  Column(
    horizontalAlignment = Alignment.CenterHorizontally,
    modifier = Modifier
      .fillMaxSize()
      .background(MadolumoTokens.lightPage)
      .statusBarsPadding()
      .navigationBarsPadding()
      .padding(horizontal = 32.dp, vertical = 24.dp),
  ) {
    Spacer(modifier = Modifier.weight(1f))

    FaceView(face = activeFace, mood = mood, size = 188.dp)

    Spacer(modifier = Modifier.height(32.dp))

    Column(
      horizontalAlignment = Alignment.CenterHorizontally,
      verticalArrangement = Arrangement.spacedBy(12.dp),
      modifier = Modifier.widthIn(max = 520.dp),
    ) {
      Text(
        text = companion.title,
        fontSize = 32.sp,
        lineHeight = 38.sp,
        fontWeight = FontWeight.Bold,
        color = MadolumoTokens.inkPrimaryLight,
        textAlign = TextAlign.Center,
      )

      val sub = if (companion.step == CompanionStep.Failed) {
        companion.errorLine ?: ""
      } else {
        companion.subtitle
      }
      Text(
        text = sub.ifEmpty { " " },
        fontSize = 16.sp,
        lineHeight = 22.sp,
        color = if (companion.step == CompanionStep.Failed) MadolumoTokens.danger else MadolumoTokens.inkSecondaryLight,
        textAlign = TextAlign.Center,
        maxLines = if (showingCompanion) 2 else 4,
        modifier = Modifier.alpha(if (sub.isEmpty()) 0f else 1f),
      )

      val mbti = if (showingCompanion) companion.companion?.mbti ?: "" else ""
      Text(
        text = mbti.ifEmpty { " " },
        fontSize = 12.sp,
        color = MadolumoTokens.inkTertiaryLight,
        modifier = Modifier.alpha(if (mbti.isEmpty()) 0f else 1f),
      )
    }

    Spacer(modifier = Modifier.weight(1f))

    // Fixed bottom action area matching iOS CompanionCreationView
    Box(
      contentAlignment = Alignment.BottomCenter,
      modifier = Modifier
        .widthIn(max = 520.dp)
        .fillMaxWidth()
        .height(176.dp),
    ) {
      when (companion.step) {
        CompanionStep.Confirm, CompanionStep.Failed -> {
          Column(
            verticalArrangement = Arrangement.spacedBy(12.dp),
            modifier = Modifier.fillMaxWidth(),
          ) {
            ProminentPillButton(
              title = companion.primaryTitle,
              enabled = !companion.isBusy,
              onClick = { dispatch(MadolumoRegisterEvent.CompanionStart) },
            )
            SecondaryPillButton(
              title = companion.secondaryTitle,
              enabled = !companion.isBusy,
              onClick = { dispatch(MadolumoRegisterEvent.CompanionNotNow) },
            )
          }
        }
        CompanionStep.Generating -> Unit
        CompanionStep.Revealed, CompanionStep.Rerolling -> {
          Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            modifier = Modifier.fillMaxWidth(),
          ) {
            ProminentPillButton(
              title = companion.primaryTitle,
              enabled = !companion.isBusy,
              onClick = { dispatch(MadolumoRegisterEvent.CompanionStartChat) },
            )
            Spacer(modifier = Modifier.height(12.dp))
            if (companion.rerollsLeft > 0) {
              SecondaryPillButton(
                title = companion.regenTitle,
                enabled = !companion.isBusy,
                onClick = { dispatch(MadolumoRegisterEvent.CompanionRegenerate) },
              )
            } else {
              Text(
                text = "No more swaps left.",
                fontSize = 12.sp,
                color = MadolumoTokens.inkTertiaryLight,
                modifier = Modifier.padding(vertical = 12.dp),
              )
            }
            if (companion.errorLine != null) {
              Text(
                text = companion.errorLine!!,
                fontSize = 12.sp,
                color = MadolumoTokens.danger,
                modifier = Modifier.padding(top = 6.dp),
              )
            } else {
              Spacer(modifier = Modifier.height(8.dp))
            }
            SecondaryPillButton(
              title = companion.secondaryTitle,
              enabled = !companion.isBusy,
              onClick = { dispatch(MadolumoRegisterEvent.CompanionLater) },
            )
          }
        }
      }
    }
  }
}

@Composable
private fun ProminentPillButton(
  title: String,
  enabled: Boolean,
  onClick: () -> Unit,
) {
  Button(
    onClick = onClick,
    enabled = enabled,
    shape = CircleShape,
    colors = ButtonDefaults.buttonColors(
      containerColor = MadolumoTokens.brandPrimaryLight,
      contentColor = Color.White,
    ),
    modifier = Modifier
      .fillMaxWidth()
      .height(50.dp),
  ) {
    Text(text = title, fontSize = 16.sp, fontWeight = FontWeight.Medium)
  }
}

@Composable
private fun SecondaryPillButton(
  title: String,
  enabled: Boolean,
  onClick: () -> Unit,
) {
  OutlinedButton(
    onClick = onClick,
    enabled = enabled,
    shape = CircleShape,
    colors = ButtonDefaults.outlinedButtonColors(
      containerColor = Color.White.copy(alpha = 0.85f),
      contentColor = MadolumoTokens.brandPrimaryLight,
    ),
    border = BorderStroke(1.dp, Color(0x1A000000)),
    modifier = Modifier
      .fillMaxWidth()
      .height(50.dp),
  ) {
    Text(text = title, fontSize = 16.sp, fontWeight = FontWeight.Medium)
  }
}

@Composable
private fun FinishedScreen(
  route: RegisterRoute,
  companion: CompanionSlice,
  session: SessionSlice,
  dispatch: (MadolumoRegisterEvent) -> Unit,
) {
  val comp = companion.companion
  Column(
    horizontalAlignment = Alignment.CenterHorizontally,
    modifier = Modifier
      .fillMaxSize()
      .background(MadolumoTokens.lightPage)
      .statusBarsPadding()
      .navigationBarsPadding()
      .padding(horizontal = 32.dp, vertical = 24.dp),
  ) {
    Spacer(modifier = Modifier.weight(1f))
    FaceView(face = comp?.face ?: "14c9e20a7", mood = "heureux", size = 132.dp)
    Spacer(modifier = Modifier.height(24.dp))
    Text(
      text = comp?.name ?: "Madolumo",
      fontSize = 32.sp,
      fontWeight = FontWeight.Bold,
      color = MadolumoTokens.inkPrimaryLight,
    )
    Spacer(modifier = Modifier.height(8.dp))
    Text(
      text = if (route == RegisterRoute.Chat) "Entered companion conversation" else "Welcome to Madolumo",
      fontSize = 16.sp,
      color = MadolumoTokens.inkSecondaryLight,
    )
    if (session.email != null) {
      Spacer(modifier = Modifier.height(4.dp))
      Text(
        text = session.email!!,
        fontSize = 13.sp,
        color = MadolumoTokens.inkTertiaryLight,
      )
    }
    Spacer(modifier = Modifier.weight(1f))
    ProminentPillButton(
      title = "Restart register flow",
      enabled = true,
      onClick = { dispatch(MadolumoRegisterEvent.ResetDemo) },
    )
  }
}
