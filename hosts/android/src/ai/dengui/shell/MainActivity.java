package ai.dengui.shell;

import android.app.Activity;
import android.os.Bundle;
import android.view.KeyEvent;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import java.io.InputStream;

/**
 * The dengui Android shell v0: a WebView host for the webcanvas backend.
 *
 * Android has no native canvas shell yet — that requires the NDK
 * cross-compile plus a JNI painter, which is a separate milestone. What
 * this shell proves is the full vertical: the same MoonBit-compiled demo
 * bundle that runs in a desktop browser runs inside an Android process,
 * with touches, text input and rendering all wired through the standard
 * web shell.
 *
 * Assets are served over a virtual https origin because ES modules are
 * subject to CORS and do not load from file:// URLs in a WebView.
 */
public class MainActivity extends Activity {
  private WebView web;

  private static String mimeFor(String path) {
    if (path.endsWith(".html")) return "text/html";
    if (path.endsWith(".js")) return "text/javascript";
    if (path.endsWith(".css")) return "text/css";
    if (path.endsWith(".json")) return "application/json";
    if (path.endsWith(".png")) return "image/png";
    if (path.endsWith(".svg")) return "image/svg+xml";
    return "application/octet-stream";
  }

  @Override
  public void onCreate(Bundle saved) {
    super.onCreate(saved);
    web = new WebView(this);
    WebSettings settings = web.getSettings();
    settings.setJavaScriptEnabled(true);
    settings.setDomStorageEnabled(true);
    settings.setAllowFileAccess(false);
    settings.setAllowContentAccess(false);

    web.setWebViewClient(new WebViewClient() {
      @Override
      public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest req) {
        if (!"dengui.app".equals(req.getUrl().getHost())) {
          return null;
        }
        String path = req.getUrl().getPath();
        if (path == null || path.length() <= 1) {
          path = "/index.html";
        }
        try {
          InputStream in = getAssets().open("www" + path);
          return new WebResourceResponse(mimeFor(path), "utf-8", in);
        } catch (Exception missing) {
          return new WebResourceResponse("text/plain", "utf-8", 404, "not found", null, null);
        }
      }
    });

    setContentView(web);
    web.loadUrl("https://dengui.app/");
  }

  @Override
  public boolean onKeyDown(int keyCode, KeyEvent event) {
    if (keyCode == KeyEvent.KEYCODE_BACK && web != null && web.canGoBack()) {
      web.goBack();
      return true;
    }
    return super.onKeyDown(keyCode, event);
  }
}
