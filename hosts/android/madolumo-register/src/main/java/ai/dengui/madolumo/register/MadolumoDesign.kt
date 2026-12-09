package ai.dengui.madolumo.register

import ai.dengui.madolumo.register.generated.MadolumoTokens as GeneratedTokens
import android.graphics.Matrix
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Email
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.graphics.PathParser
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

object MadolumoTokens {
  val brandPrimaryLight: Color get() = GeneratedTokens.Light.accent.primary
  val brandPrimaryDark: Color get() = GeneratedTokens.Dark.accent.primary
  val logoAccentLight: Color get() = GeneratedTokens.Light.brand.logoAccent
  val logoAccentDark: Color get() = GeneratedTokens.Dark.brand.logoAccent

  val nightPanel: Color get() = GeneratedTokens.Dark.night.panel
  val lightPage: Color get() = GeneratedTokens.Light.surface.page
  val lightSheet: Color get() = GeneratedTokens.Light.surface.conversation
  val lightField: Color get() = GeneratedTokens.Light.surface.field
  val lightSeparator: Color get() = GeneratedTokens.Light.line.separator

  val inkPrimaryLight: Color get() = GeneratedTokens.Light.ink.primary
  val inkSecondaryLight: Color get() = GeneratedTokens.Light.ink.secondary
  val inkTertiaryLight: Color get() = GeneratedTokens.Light.ink.tertiary

  val inkPrimaryDark: Color get() = GeneratedTokens.Dark.ink.primary
  val inkSecondaryDark: Color get() = GeneratedTokens.Dark.ink.secondary
  val danger: Color get() = GeneratedTokens.Light.ink.danger
}

@Composable
fun CityBand(height: Dp, modifier: Modifier = Modifier) {
  Box(
    modifier = modifier
      .fillMaxWidth()
      .height(height),
    contentAlignment = Alignment.BottomCenter,
  ) {
    Image(
      painter = painterResource(id = R.drawable.city_band),
      contentDescription = null,
      contentScale = ContentScale.Crop,
      alignment = Alignment.TopCenter,
      modifier = Modifier.fillMaxSize(),
    )
    Box(
      modifier = Modifier
        .fillMaxWidth()
        .height(48.dp)
        .background(
          Brush.verticalGradient(
            colors = listOf(
              MadolumoTokens.nightPanel.copy(alpha = 0f),
              MadolumoTokens.nightPanel,
            ),
          ),
        ),
    )
  }
}

private object LogoPathsData {
  const val WIDTH = 299.4f
  const val HEIGHT = 41.0f
  const val MARK_ORIGIN_Y = 11.3832f

  const val WORD_SVG_PATH =
    "M80.84614594131708 40.88849473713993Q77.97373012419894 40.88849473713993 75.75346872501562 39.94134237957753Q73.53320732583231 38.994190022015125 72.26660366291615 37.08615278588417Q71.0 35.1781155497532 71.0 32.29762845092288Q71.0 29.85151007821627 71.87307042328415 28.193599617613533Q72.7461408465683 26.535689157010797 74.2844347400295 25.49861320874123Q75.82272863349068 24.461537260471662 77.84254970515721 23.919540090775378Q79.86237077682375 23.377542921079097 82.13479229892803 23.188908465763678Q84.71052040512038 22.971124284804983 86.25881276946758 22.71159905478637Q87.80710513381479 22.452073824767755 88.49238461258116 21.96892036438406Q89.17766409134754 21.485766904000368 89.17766409134754 20.613058954240564V20.47140316259917Q89.17766409134754 19.575573405442395 88.6896963542867 18.916439960409548Q88.20172861722585 18.257306515376705 87.30824609710791 17.890459053322814Q86.41476357698997 17.523611591268924 85.15635974000547 17.523611591268924Q83.87265979848175 17.523611591268924 82.90593982536659 17.91027467745905Q81.93921985225143 18.296937763649172 81.36825788811406 19.008772586299997Q80.79729592397669 19.72060740895082 80.65491547202953 20.697387434221874L72.00895033420247 20.450203556059122Q72.31382865146777 17.459257739615218 73.9426483833762 15.303981466083048Q75.57146811528462 13.148705192550878 78.46683459749846 11.983946486729607Q81.36220107971229 10.819187780908337 85.43293111829836 10.819187780908337Q88.47857139121706 10.819187780908337 90.89849606281686 11.485857255979678Q93.31842073441666 12.152526731051019 95.01102464019417 13.440934806922888Q96.70362854597167 14.729342882794757 97.58790441332297 16.5844401029574Q98.47218028067428 18.439537323120042 98.47218028067428 20.817838281462684V40.38317757009346H89.3971420872852V36.310287254881636H89.25885688338046Q88.41890684499919 37.85659915302123 87.23264469945124 38.87235183222829Q86.0463825539033 39.888104511435344 84.46954245802677 40.38829962428764Q82.89270236215023 40.88849473713993 80.84614594131708 40.88849473713993ZM83.69016143295252 34.73781812206329Q85.26030170531752 34.73781812206329 86.5231051307833 34.14041718319755Q87.7859085562491 33.54301624433181 88.52298311483219 32.47396796089467Q89.26005767341529 31.40491967745752 89.26005767341529 29.97112614537511V27.31241278170704Q88.88001462936958 27.484303866842083 88.34573052841648 27.647522341515696Q87.81144642746337 27.81074081618931 87.14978164130142 27.95522817221479Q86.48811685513948 28.099715528240274 85.73177393377523 28.233482182917196Q84.97543101241098 28.36724883759412 84.15175170668653 28.50035329910918Q82.877201350841 28.69657733349878 81.9121674987061 29.123234733347303Q80.94713364657119 29.549892133195826 80.4055645606089 30.22769976952505Q79.86399547464659 30.905507405854273 79.86399547464659 31.866865572570084Q79.86399547464659 32.77305771148651 80.35039736382734 33.41984717632148Q80.83679925300808 34.06663664115645 81.69540994377616 34.40222738160987Q82.55402063454423 34.73781812206329 83.69016143295252 34.73781812206329ZM115.02832397276832 40.96763349038975Q111.3787241862199 40.96763349038975 108.59827837809641 39.12988418936033Q105.81783256997294 37.292134888330914 104.2629140869549 33.903500785797Q102.70799560393685 30.514866683263087 102.70799560393685 25.863055591048482Q102.70799560393685 21.257980425349466 104.30140075568701 17.880368254654044Q105.89480590743717 14.50275608395862 108.66495251780219 12.660971932433478Q111.43509912816721 10.819187780908337 114.9473758588606 10.819187780908337Q116.93937389605513 10.819187780908337 118.49929023784733 11.380699057508018Q120.05920657963954 11.942210334107699 121.24251298375916 12.993740350105497Q122.42581938787878 14.045270366103296 123.2486580978905 15.545199584389959H123.3224987323596V0.0H132.69121614020563V40.38317757009346H123.43380088363295V35.853993085458455H123.33297719653243Q122.62493511583203 37.4616106596227 121.43283552303214 38.60775904552402Q120.24073593023225 39.75390743142533 118.6279387974015 40.360770460907545Q117.01514166457073 40.96763349038975 115.02832397276832 40.96763349038975ZM117.78284238781606 33.5204644604264Q119.55896801958296 33.5204644604264 120.88037196507798 32.5738585003556Q122.20177591057302 31.627252540284786 122.93402901683874 29.904486237118178Q123.66628212310444 28.18171993395157 123.66628212310444 25.860164654728408Q123.66628212310444 23.524395313608313 122.93475175091875 21.818974734982042Q122.20322137873306 20.11355415635577 120.88181743323803 19.171405178983917Q119.56041348774299 18.22925620161206 117.78284238781606 18.22925620161206Q116.05236829843756 18.22925620161206 114.79848051096931 19.155505823218657Q113.54459272350107 20.081755444825255 112.87738704464843 21.78356255155022Q112.21018136579578 23.485369658275186 112.21018136579578 25.860164654728408Q112.21018136579578 28.22676861836253 112.87810977872843 29.947487496006715Q113.5460381916611 31.668206373650897 114.80064871320937 32.59433541703865Q116.05525923475763 33.5204644604264 117.78284238781606 33.5204644604264ZM152.03186914945874 41.0153346161419Q147.50087393668488 41.0153346161419 144.0985635383803 39.14132613231228Q140.69625314007573 37.26731764848266 138.81754493275395 33.87272059092316Q136.93883672543217 30.478123533363657 136.93883672543217 25.92015213484519Q136.93883672543217 21.352785391785275 138.81754493275395 17.960417077383987Q140.69625314007573 14.568048762982695 144.0985635383803 12.683500391822832Q147.50087393668488 10.79895202066297 152.03186914945874 10.79895202066297Q156.5853896050531 10.79895202066297 159.97330528918968 12.683500391822832Q163.36122097332623 14.568048762982695 165.239929180648 17.960417077383987Q167.11863738796978 21.352785391785275 167.11863738796978 25.92015213484519Q167.11863738796978 30.478123533363657 165.239929180648 33.87272059092316Q163.36122097332623 37.26731764848266 159.97330528918968 39.14132613231228Q156.5853896050531 41.0153346161419 152.03186914945874 41.0153346161419ZM152.03186914945874 33.63176880265787Q153.70813428616134 33.63176880265787 154.96930928998322 32.71642154190585Q156.2304842938051 31.801074281153838 156.93334581587357 30.06849019612386Q157.63620733794207 28.335906111093884 157.63620733794207 25.9109970130096Q157.63620733794207 23.453926171125655 156.93334581587357 21.73477337661191Q156.2304842938051 20.015620582098162 154.96930928998322 19.099069208122586Q153.70813428616134 18.182517834147006 152.03186914945874 18.182517834147006Q150.37355169465886 18.182517834147006 149.10099349120787 19.096539738091913Q147.8284352877569 20.01056164203682 147.1255737656884 21.731521172501218Q146.4227122436199 23.452480702965616 146.4227122436199 25.9109970130096Q146.4227122436199 28.340965051155223 147.1255737656884 30.07101966615453Q147.8284352877569 31.801074281153838 149.09846402117722 32.71642154190585Q150.36849275459753 33.63176880265787 152.03186914945874 33.63176880265787ZM180.73786818482608 0.0V40.38317757009346H171.36915077698006V0.0ZM196.16664866979156 40.95317880878939Q193.05247328480547 40.95317880878939 190.80468785029564 39.59448338967756Q188.55690241578583 38.235787970565745 187.36209201694368 35.702097162875894Q186.16728161810155 33.16840635518604 186.16728161810155 29.663235309970716V11.389189019604267H195.53599902594758V27.754455775816307Q195.53599902594758 30.279579446374257 196.77724059549308 31.651035404978234Q198.0184821650386 33.02249136358221 200.25390991869372 33.02249136358221Q201.74094302826953 33.02249136358221 202.8449232151088 32.39623858436385Q203.94890340194803 31.76998580514549 204.55600138271106 30.501521482255974Q205.1630993634741 29.233057159366453 205.1630993634741 27.330453276634216V11.389189019604267H214.5332622394801V40.38317757009346H205.38799659678034L205.35137610943795 32.725121752179675H206.51691059839223Q205.21971316064628 36.46265515325783 202.74041033679634 38.70791698102361Q200.26110751294644 40.95317880878939 196.16664866979156 40.95317880878939ZM219.9644778797838 40.38317757009346V11.389189019604267H228.88918420087512L229.00964625289785 18.327044167418347H228.5146877326837Q229.22887565202524 15.730105279386045 230.61099853132652 14.067073341709712Q231.9931214106278 12.404041404033379 233.84165421838514 11.607278187990747Q235.69018702614252 10.810514971948116 237.72856003828696 10.810514971948116Q240.96740395333444 10.810514971948116 243.314203427544 12.73806769720444Q245.66100290175353 14.665620422460766 246.28196293296656 18.476417053107905H245.4202127458197Q245.97058118523282 15.934280373880242 247.41883694954288 14.231978367477936Q248.8670927138529 12.52967636107563 250.9068513186039 11.670095666511873Q252.9466099233549 10.810514971948116 255.2469357226766 10.810514971948116Q258.0612342114372 10.810514971948116 260.2462329106163 12.035803871943015Q262.4312316097954 13.261092771937914 263.6751474990609 15.546521474636883Q264.91906338832644 17.83195017733585 264.91906338832644 21.03031789596393V40.38317757009346H255.55034598048044V23.10653991029363Q255.55034598048044 20.829877443448776 254.34289866070114 19.62219949155285Q253.13545134092183 18.414521539656917 251.26379111196115 18.414521539656917Q249.94045216321905 18.414521539656917 248.96939632803952 19.013654953559257Q247.99834049286002 19.612788367461597 247.4615317182933 20.692171401874326Q246.92472294372655 21.771554436287055 246.92472294372655 23.235182606561164V40.38317757009346H237.95881832438374V22.989460562308818Q237.95881832438374 20.886770679460508 236.79382638773907 19.650646109558714Q235.6288344510944 18.414521539656917 233.72070756671786 18.414521539656917Q232.46092095564433 18.414521539656917 231.46735609501727 19.006804975261478Q230.4737912343902 19.599088410866038 229.90349326101 20.714234764635904Q229.33319528762982 21.829381118405767 229.33319528762982 23.414415100439687V40.38317757009346ZM284.26644858871106 41.0153346161419Q279.7354533759372 41.0153346161419 276.33314297763263 39.14132613231228Q272.93083257932807 37.26731764848266 271.0521243720063 33.87272059092316Q269.1734161646845 30.478123533363657 269.1734161646845 25.92015213484519Q269.1734161646845 21.352785391785275 271.0521243720063 17.960417077383987Q272.93083257932807 14.568048762982695 276.33314297763263 12.683500391822832Q279.7354533759372 10.79895202066297 284.26644858871106 10.79895202066297Q288.8199690443054 10.79895202066297 292.20788472844197 12.683500391822832Q295.59580041257857 14.568048762982695 297.47450861990035 17.960417077383987Q299.3532168272221 21.352785391785275 299.3532168272221 25.92015213484519Q299.3532168272221 30.478123533363657 297.47450861990035 33.87272059092316Q295.59580041257857 37.26731764848266 292.20788472844197 39.14132613231228Q288.8199690443054 41.0153346161419 284.26644858871106 41.0153346161419ZM284.26644858871106 33.63176880265787Q285.9427137254137 33.63176880265787 287.2038887292356 32.71642154190585Q288.46506373305743 31.801074281153838 289.16792525512597 30.06849019612386Q289.87078677719444 28.335906111093884 289.87078677719444 25.9109970130096Q289.87078677719444 23.453926171125655 289.16792525512597 21.73477337661191Q288.46506373305743 20.015620582098162 287.2038887292356 19.099069208122586Q285.9427137254137 18.182517834147006 284.26644858871106 18.182517834147006Q282.60813113391123 18.182517834147006 281.3355729304602 19.096539738091913Q280.0630147270092 20.01056164203682 279.36015320494073 21.731521172501218Q278.65729168287226 23.452480702965616 278.65729168287226 25.9109970130096Q278.65729168287226 28.340965051155223 279.36015320494073 30.07101966615453Q280.0630147270092 31.801074281153838 281.3330434604295 32.71642154190585Q282.60307219384987 33.63176880265787 284.26644858871106 33.63176880265787Z"
}

private fun parseSvgPath(data: String): Path =
  PathParser.createPathFromPathData(data).asComposePath()

private fun markBodyPath(): Path = Path().apply {
  moveTo(10f, 0f)
  cubicTo(11.657f, 0f, 13f, 1.343f, 13f, 3f)
  lineTo(13f, 14f)
  cubicTo(13f, 6.268f, 19.268f, 0f, 27f, 0f)
  cubicTo(32.386f, 0f, 37.061f, 3.042f, 39.402f, 7.502f)
  cubicTo(41.611f, 3.056f, 46.199f, 0f, 51.5f, 0f)
  cubicTo(58.956f, 0f, 65f, 6.044f, 65f, 13.5f)
  lineTo(65f, 29f)
  lineTo(7f, 29f)
  lineTo(7f, 5f)
  lineTo(2.5f, 5f)
  cubicTo(1.119f, 5f, 0f, 3.881f, 0f, 2.5f)
  cubicTo(0f, 1.119f, 1.119f, 0f, 2.5f, 0f)
  lineTo(10f, 0f)
  close()
}

private fun markCavityPath(): Path = Path().apply {
  for (originX in listOf(13f, 38f)) {
    moveTo(originX, 18f)
    cubicTo(originX, 13.582f, originX + 3.582f, 10f, originX + 8f, 10f)
    cubicTo(originX + 12.418f, 10f, originX + 16f, 13.582f, originX + 16f, 18f)
    lineTo(originX + 16f, 29f)
    lineTo(originX, 29f)
    close()
  }
}

@Composable
fun LogoLockup(width: Dp = 210.dp, modifier: Modifier = Modifier) {
  val height = width * (LogoPathsData.HEIGHT / LogoPathsData.WIDTH)
  val wordPath = remember { parseSvgPath(LogoPathsData.WORD_SVG_PATH) }
  val bodyPath = remember { markBodyPath() }
  val cavityPath = remember { markCavityPath() }

  Canvas(modifier = modifier.size(width = width, height = height)) {
    val s = size.width / LogoPathsData.WIDTH
    withTransform({
      scale(scaleX = s, scaleY = s, pivot = Offset.Zero)
    }) {
      drawPath(wordPath, color = MadolumoTokens.brandPrimaryDark)
      withTransform({
        translate(left = 0f, top = LogoPathsData.MARK_ORIGIN_Y)
      }) {
        drawPath(bodyPath, color = MadolumoTokens.brandPrimaryDark)
        drawPath(cavityPath, color = MadolumoTokens.logoAccentDark)
      }
    }
  }
}

enum class ProviderMark { Apple, Google, Envelope }

private object AppleIconPaths {
  const val APPLE =
    "M19.6 13.1c-.03-2.92 2.38-4.33 2.49-4.4-1.36-1.99-3.47-2.26-4.22-2.29-1.78-.18-3.51 1.06-4.42 1.06-.92 0-2.33-1.04-3.84-1.01-1.96.03-3.78 1.15-4.79 2.91-2.06 3.56-.52 8.81 1.46 11.69.98 1.41 2.13 2.99 3.64 2.93 1.47-.06 2.02-.95 3.8-.95 1.77 0 2.28.95 3.82.91 1.58-.03 2.57-1.42 3.52-2.84 1.12-1.63 1.57-3.22 1.59-3.3-.03-.02-3.03-1.16-3.05-4.71zM16.72 4.49c.8-.98 1.35-2.34 1.2-3.7-1.16.05-2.59.78-3.42 1.75-.74.85-1.39 2.24-1.22 3.56 1.3.1 2.63-.65 3.44-1.61z"
}

@Composable
private fun GoogleMark(size: Dp) {
  val paths = remember {
    val red = parseSvgPath("M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z")
    val blue = parseSvgPath("M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z")
    val yellow = parseSvgPath("M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z")
    val green = parseSvgPath("M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z")
    listOf(
      red to Color(0xFFEA4335),
      blue to Color(0xFF4285F4),
      yellow to Color(0xFFFBBC05),
      green to Color(0xFF34A853),
    )
  }
  Canvas(modifier = Modifier.size(size)) {
    val s = min(this.size.width, this.size.height) / 48f
    withTransform({
      scale(s, s, Offset.Zero)
    }) {
      for ((p, color) in paths) {
        drawPath(p, color = color)
      }
    }
  }
}

@Composable
private fun AppleMark(size: Dp, tint: Color) {
  val path = remember { parseSvgPath(AppleIconPaths.APPLE) }
  Canvas(modifier = Modifier.size(size)) {
    val s = min(this.size.width, this.size.height) / 24f
    withTransform({
      scale(s, s, Offset.Zero)
    }) {
      drawPath(path, color = tint)
    }
  }
}

@Composable
fun ProviderButton(
  title: String,
  mark: ProviderMark,
  tint: Color?,
  enabled: Boolean = true,
  onClick: () -> Unit,
) {
  val bgColor = tint ?: Color.White.copy(alpha = 0.14f)
  val borderColor = if (tint != null) {
    Color(0xFF78E5A4).copy(alpha = 0.35f)
  } else {
    Color.White.copy(alpha = 0.22f)
  }
  Surface(
    shape = CircleShape,
    color = bgColor,
    border = BorderStroke(1.dp, borderColor),
    modifier = Modifier
      .fillMaxWidth()
      .height(48.dp)
      .clip(CircleShape)
      .clickable(enabled = enabled, onClick = onClick),
  ) {
    Row(
      modifier = Modifier.fillMaxSize(),
      horizontalArrangement = Arrangement.Center,
      verticalAlignment = Alignment.CenterVertically,
    ) {
      when (mark) {
        ProviderMark.Apple -> AppleMark(size = 16.dp, tint = MadolumoTokens.inkPrimaryDark)
        ProviderMark.Google -> GoogleMark(size = 14.dp)
        ProviderMark.Envelope -> Icon(
          imageVector = Icons.Rounded.Email,
          contentDescription = null,
          tint = MadolumoTokens.inkPrimaryDark,
          modifier = Modifier.size(16.dp),
        )
      }
      Spacer(modifier = Modifier.width(8.dp))
      Text(
        text = title,
        color = MadolumoTokens.inkPrimaryDark,
        fontSize = 18.sp,
        fontWeight = FontWeight.Normal,
      )
    }
  }
}

private data class PalettePair(
  val start: Color,
  val end: Color,
  val ink: Color,
)

private val avatarPalettes = listOf(
  PalettePair(Color(0xFF8B5CF6), Color(0xFFF65CC7), Color(0xFF0A0A0C)), // violet -> pink (matches 0x9f3b1204 feel)
  PalettePair(Color(0xFFF08A24), Color(0xFFE83F6E), Color(0xFF0A0A0C)), // orange -> coral (matches 0x4c9e20a7 feel)
  PalettePair(Color(0xFF3B93F0), Color(0xFF3ECFBE), Color(0xFF0A0A0C)), // blue -> aqua
  PalettePair(Color(0xFF3ECF8E), Color(0xFFEAE029), Color(0xFF0A0A0C)), // green -> lime
  PalettePair(Color(0xFFE152B0), Color(0xFF5C6DF6), Color(0xFF0A0A0C)), // rose -> indigo
  PalettePair(Color(0xFFF0B429), Color(0xFFF04624), Color(0xFF0A0A0C)), // amber -> red-orange
)

@Composable
fun FaceView(
  face: String?,
  mood: String,
  size: Dp,
  modifier: Modifier = Modifier,
) {
  val raw = remember(face) {
    val clean = face?.removePrefix("1") ?: "4c9e20a7"
    clean.toLongOrNull(16) ?: 0x4c9e20a7L
  }
  val paletteIndex = remember(face, raw) {
    if (face == "19f3b1204") 0
    else if (face == "14c9e20a7") 1
    else (raw % avatarPalettes.size).toInt()
  }
  val palette = avatarPalettes[paletteIndex]

  val infinite = rememberInfiniteTransition(label = "face_breath")
  val phase by infinite.animateFloat(
    initialValue = 0f,
    targetValue = (2 * PI).toFloat(),
    animationSpec = infiniteRepeatable(
      animation = tween(durationMillis = 3600, easing = LinearEasing),
      repeatMode = RepeatMode.Restart,
    ),
    label = "breath_phase",
  )

  Canvas(modifier = modifier.size(size)) {
    val w = this.size.width
    val h = this.size.height
    val breathScale = 1f + 0.014f * sin(phase)
    val radius = (min(w, h) * 0.44f) * breathScale
    val cx = w / 2f
    val cy = h / 2f

    // Circular gradient companion surface
    drawCircle(
      brush = Brush.linearGradient(
        colors = listOf(palette.start, palette.end),
        start = Offset(cx - radius * 0.5f, cy - radius),
        end = Offset(cx + radius * 0.5f, cy + radius),
      ),
      radius = radius,
      center = Offset(cx, cy),
    )

    val gazeDx = when (mood) {
      "curieux" -> -radius * 0.05f
      "surpris" -> 0f
      "timide" -> radius * 0.06f
      else -> radius * 0.03f * cos(phase)
    }
    val eyeY = cy - radius * 0.10f + radius * 0.015f * sin(phase)
    val eyeSpread = radius * 0.30f
    val strokeW = (radius * 0.055f).coerceAtLeast(3f)

    if (mood == "heureux") {
      // Smiling arched eyes matching iOS FaceView "heureux"
      for (dir in listOf(-1f, 1f)) {
        val ex = cx + dir * eyeSpread + gazeDx
        val ew = radius * 0.22f
        val eh = radius * 0.24f
        val arch = Path().apply {
          moveTo(ex - ew / 2f, eyeY + eh * 0.35f)
          lineTo(ex - ew / 2f, eyeY - eh * 0.05f)
          cubicTo(
            ex - ew / 2f, eyeY - eh * 0.48f,
            ex + ew / 2f, eyeY - eh * 0.48f,
            ex + ew / 2f, eyeY - eh * 0.05f,
          )
          lineTo(ex + ew / 2f, eyeY + eh * 0.35f)
        }
        drawPath(
          path = arch,
          color = palette.ink,
          style = Stroke(width = strokeW, cap = StrokeCap.Round),
        )
      }
    } else if (mood == "neutre") {
      // Horizontal pill/oval eyes while morphing
      for (dir in listOf(-1f, 1f)) {
        val ex = cx + dir * eyeSpread
        val ew = radius * 0.20f
        val eh = radius * 0.24f
        drawRoundRect(
          color = palette.ink,
          topLeft = Offset(ex - ew / 2f, eyeY - eh / 2f),
          size = Size(ew, eh),
          cornerRadius = CornerRadius(ew / 2f, ew / 2f),
          style = Stroke(width = strokeW),
        )
      }
    } else {
      // "curieux" / "surpris" / "timide": expressive outlined oval eyes
      val leftRatio = if (mood == "curieux") 1.08f else 0.96f
      val rightRatio = if (mood == "curieux") 0.88f else 1.04f
      val ratios = listOf(-1f to leftRatio, 1f to rightRatio)
      for ((dir, scaleEye) in ratios) {
        val ex = cx + dir * eyeSpread + gazeDx
        val ew = radius * 0.21f * scaleEye
        val eh = radius * 0.26f * scaleEye
        drawRoundRect(
          color = palette.ink,
          topLeft = Offset(ex - ew / 2f, eyeY - eh / 2f),
          size = Size(ew, eh),
          cornerRadius = CornerRadius(ew / 2f, ew / 2f),
          style = Stroke(width = strokeW),
        )
      }
    }
  }
}
