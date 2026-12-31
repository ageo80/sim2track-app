package racing.sim2track.app;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.DownloadManager;
import android.content.ClipData;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.net.Uri;
import android.net.http.SslError;
import android.os.Environment;
import android.view.ContextThemeWrapper;
import android.view.View;
import android.webkit.CookieManager;
import android.webkit.JsResult;
import android.webkit.RenderProcessGoneDetail;
import android.webkit.SslErrorHandler;
import android.webkit.URLUtil;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import io.flutter.plugin.platform.PlatformView;

import java.util.HashMap;
import java.util.Map;

/**
 * Il portale dentro l'app. L'accesso resta nei cookie di questa pagina, separati da quelli del browser.
 * Restano nell'app solo il portale e l'accesso con Steam: gli altri siti si aprono nel browser.
 */
final class PortalView implements PlatformView {
    static final int PICK = 73;

    interface Listener { void onEvent(Map<String, Object> event); }

    private final Activity activity;
    private final Listener listener;
    private final WebView web;
    private ValueCallback<Uri[]> picking;
    private boolean failed, alive = true;

    @SuppressWarnings("SetJavaScriptEnabled")
    PortalView(Activity activity, String url, String version, Listener listener) {
        this.activity = activity; this.listener = listener;
        // Tema del telefono: senza, menu a tendina e finestre hanno l'aspetto di Android 2
        web = new WebView(new ContextThemeWrapper(activity, android.R.style.Theme_DeviceDefault_NoActionBar));
        web.setBackgroundColor(0xFF1B2834);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setAllowFileAccess(false);
        s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        s.setUserAgentString(s.getUserAgentString() + " Sim2TrackApp/" + version);
        CookieManager.getInstance().setAcceptCookie(true);
        // Le pagine che passano dalla cache del portale non portano il nome dell'app: il cookie sì
        Uri u = Uri.parse(url);
        if ("https".equals(u.getScheme())) CookieManager.getInstance().setCookie("https://" + u.getHost() + "/", "s2t_app=1; Path=/; Secure; SameSite=Lax; Max-Age=31536000");
        web.setWebViewClient(new Pages());
        web.setWebChromeClient(new Chrome());
        web.setDownloadListener((link, agent, disposition, mime, size) -> download(link, agent, disposition, mime));
        web.resumeTimers();
        web.loadUrl(url);
    }

    @Override public View getView() { return web; }

    @Override public void dispose() {
        if (!alive) return;
        alive = false;
        picked(null);
        CookieManager.getInstance().flush();
        web.resumeTimers();
        web.stopLoading();
        web.destroy();
    }

    void open(String url) { if (alive) { visible(true); web.loadUrl(url); } }

    void reload() { if (alive) web.reload(); }

    /** Pagina precedente. Falso se non ce n'è una: decide l'app. */
    boolean back() {
        if (!alive || !web.canGoBack()) return false;
        web.goBack();
        return true;
    }

    /** Fuori dallo schermo le pagine si fermano: il live non consuma rete e batteria. */
    void visible(boolean on) {
        if (!alive) return;
        if (on) { web.onResume(); web.resumeTimers(); }
        else { web.onPause(); web.pauseTimers(); CookieManager.getInstance().flush(); }
    }

    private void send(String state, Object value) {
        if (!alive) return;
        Map<String, Object> m = new HashMap<>(); m.put("state", state); m.put("value", value);
        listener.onEvent(m);
    }

    private static boolean inside(Uri u) {
        String h = u.getHost();
        if (h == null || !"https".equals(u.getScheme())) return false;
        return h.equals("sim2track.racing") || h.endsWith(".sim2track.racing") || h.equals("steamcommunity.com") || h.endsWith(".steampowered.com");
    }

    private void outside(Uri u) {
        String s = u.getScheme();
        if (!"https".equals(s) && !"http".equals(s) && !"mailto".equals(s) && !"tel".equals(s)) return;
        try { activity.startActivity(new Intent(Intent.ACTION_VIEW, u)); }
        catch (RuntimeException e) { send("note", "Nessuna app può aprire questo collegamento"); }
    }

    private void download(String link, String agent, String disposition, String mime) {
        Uri u = Uri.parse(link);
        // L'aggiornamento dell'app passa dal browser, che sa avviare l'installazione
        if (!inside(u) || (u.getPath() != null && u.getPath().endsWith(".apk"))) { outside(u); return; }
        try {
            String name = URLUtil.guessFileName(link, disposition, mime);
            DownloadManager.Request q = new DownloadManager.Request(u).setTitle(name).setMimeType(mime)
                    .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                    .setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, name);
            String cookie = CookieManager.getInstance().getCookie(link);
            if (cookie != null) q.addRequestHeader("Cookie", cookie);
            if (agent != null) q.addRequestHeader("User-Agent", agent);
            ((DownloadManager) activity.getSystemService(Context.DOWNLOAD_SERVICE)).enqueue(q);
            send("note", "Scarico " + name + " nella cartella Download");
        } catch (RuntimeException e) { send("note", "Download non riuscito"); }
    }

    /** Risposta della scelta dei file: uno o più. */
    void picked(Intent data) {
        ValueCallback<Uri[]> c = picking; picking = null;
        if (c == null) return;
        Uri[] out = null;
        ClipData many = data == null ? null : data.getClipData();
        if (many != null && many.getItemCount() > 0) {
            out = new Uri[many.getItemCount()];
            for (int i = 0; i < out.length; i++) out[i] = many.getItemAt(i).getUri();
        } else if (data != null && data.getData() != null) out = new Uri[]{data.getData()};
        c.onReceiveValue(out);
    }

    private final class Pages extends WebViewClient {
        @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
            if (!r.isForMainFrame() || inside(r.getUrl())) return false;
            outside(r.getUrl());
            return true;
        }
        @Override public void onPageStarted(WebView v, String url, Bitmap icon) { failed = false; send("loading", 0); }
        @Override public void onPageFinished(WebView v, String url) { if (!failed) send("ready", url); }
        @Override public void onReceivedError(WebView v, WebResourceRequest r, WebResourceError e) {
            if (!r.isForMainFrame()) return;
            failed = true; send("error", "Il portale non si apre. Controlla la connessione a internet e riprova.");
        }
        @Override public void onReceivedSslError(WebView v, SslErrorHandler h, SslError e) {
            h.cancel();
            if (e.getUrl() != null && e.getUrl().equals(v.getUrl())) { failed = true; send("error", "La connessione al portale non è sicura: pagina bloccata."); }
        }
        @Override public boolean onRenderProcessGone(WebView v, RenderProcessGoneDetail d) {
            send("gone", null);      // Android ha chiuso la pagina per liberare memoria: l'app la ricrea
            return true;
        }
    }

    private final class Chrome extends WebChromeClient {
        @Override public void onProgressChanged(WebView v, int p) { if (!failed) send("loading", p); }
        @Override public boolean onJsAlert(WebView v, String url, String message, JsResult r) { return ask(message, r, false); }
        @Override public boolean onJsConfirm(WebView v, String url, String message, JsResult r) { return ask(message, r, true); }
        private boolean ask(String message, JsResult r, boolean choice) {
            if (activity.isFinishing()) { r.cancel(); return true; }
            AlertDialog.Builder b = new AlertDialog.Builder(activity, android.R.style.Theme_DeviceDefault_Dialog_Alert).setMessage(message)
                    .setPositiveButton(choice ? "Conferma" : "Ho capito", (d, w) -> r.confirm()).setOnCancelListener(d -> r.cancel());
            if (choice) b.setNegativeButton("Annulla", (d, w) -> r.cancel());
            b.show();
            return true;
        }
        @Override public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> cb, FileChooserParams p) {
            picked(null);
            picking = cb;
            // I file del MyChron non hanno un tipo noto ad Android: con un filtro resterebbero grigi
            Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*");
            i.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, p.getMode() == FileChooserParams.MODE_OPEN_MULTIPLE);
            try { activity.startActivityForResult(i, PICK); }
            catch (RuntimeException e) { picked(null); send("note", "Impossibile aprire i file del telefono"); }
            return true;
        }
    }
}
