package racing.sim2track.app;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.location.LocationManager;
import android.net.ConnectivityManager;
import android.net.LinkAddress;
import android.net.LinkProperties;
import android.net.MacAddress;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.net.NetworkRequest;
import android.net.Uri;
import android.net.wifi.ScanResult;
import android.net.wifi.WifiManager;
import android.net.wifi.WifiNetworkSpecifier;
import android.os.Handler;
import android.os.Looper;
import android.provider.OpenableColumns;
import android.view.WindowManager;
import android.webkit.CookieManager;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.StandardMessageCodec;
import io.flutter.plugin.platform.PlatformView;
import io.flutter.plugin.platform.PlatformViewFactory;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.DatagramSocket;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.Socket;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

/**
 * Ponte tra le schermate Flutter e Android: Wi-Fi del MyChron, scarico dei turni, invio al portale, scelta di un file.
 * Il Wi-Fi del MyChron è richiesto come rete dedicata: il telefono resta su internet con la rete dati.
 */
public class MainActivity extends FlutterActivity {
    private static final String AIM_HOST = "10.0.0.1";
    private static final int ASK_LOCATION = 71, PICK_FILE = 72;

    private final Handler main = new Handler(Looper.getMainLooper());
    private final ExecutorService aimThread = Executors.newSingleThreadExecutor();
    private final ExecutorService webThread = Executors.newFixedThreadPool(2);
    private MethodChannel channel;
    private MethodChannel.Result waitingPermission, waitingFile;
    private volatile AimClient aim;
    private volatile boolean cancelled;
    private ConnectivityManager.NetworkCallback wifiHold;
    private PortalView portal;
    private boolean portalVisible = true;

    @Override
    public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        channel = new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "sim2track/native");
        channel.setMethodCallHandler(this::onCall);
        engine.getPlatformViewsController().getRegistry().registerViewFactory("sim2track/portale", new PlatformViewFactory(StandardMessageCodec.INSTANCE) {
            @Override public PlatformView create(Context context, int id, Object args) {
                Map<?, ?> a = (Map<?, ?>) args;
                portalVisible = true;
                // serve l'Activity e non il contesto ricevuto: menu a tendina e conferme aprono finestre
                portal = new PortalView(MainActivity.this, (String) a.get("url"), (String) a.get("version"), e -> channel.invokeMethod("portal", e));
                return portal;
            }
        });
    }

    private void onCall(MethodCall call, MethodChannel.Result result) {
        switch (call.method) {
            case "init": result.success(getFilesDir().getAbsolutePath()); break;
            case "scan": scan(result); break;
            case "connect": {
                cancelled = false;
                String ssid = call.argument("ssid"), bssid = call.argument("bssid");
                boolean current = Boolean.TRUE.equals(call.argument("current"));
                run(aimThread, result, () -> connect(ssid, bssid, current));
                break;
            }
            case "download": {
                String name = call.argument("name"), path = call.argument("path");
                Number size = call.argument("size");
                run(aimThread, result, () -> {
                    AimClient c = aim;
                    if (c == null) throw new IOException("Il collegamento con il MyChron è chiuso");
                    File dst = new File(path); File dir = dst.getParentFile();
                    if (dir != null) dir.mkdirs();
                    c.download(name, size.longValue(), dst, progress("down"));
                    return true;
                });
                break;
            }
            case "disconnect": run(aimThread, result, () -> { releaseWifi(); return true; }); break;
            case "cancel": { cancelled = true; AimClient c = aim; if (c != null) c.close(); result.success(true); break; }
            case "http": {
                String method = call.argument("method"), url = call.argument("url"), body = call.argument("body"), file = call.argument("file");
                Map<String, String> headers = call.argument("headers");
                run(webThread, result, () -> {
                    PortalHttp.Reply r = PortalHttp.send(method, url, headers == null ? new HashMap<>() : headers, body, file == null ? null : new File(file), file == null ? null : progress("up"));
                    Map<String, Object> o = new HashMap<>(); o.put("code", r.code); o.put("body", r.body); return o;
                });
                break;
            }
            case "keepScreen":
                if (Boolean.TRUE.equals(call.arguments)) getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
                else getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
                result.success(true); break;
            case "openUrl":
                try {
                    Uri page = Uri.parse((String) call.arguments);
                    Intent i = new Intent(Intent.ACTION_VIEW, page);
                    startActivity(i); result.success(true);
                }
                catch (RuntimeException e) { result.error("io", "Nessun browser disponibile", null); }
                break;
            case "portalOpen": if (portal != null) { portalVisible = true; portal.open((String) call.arguments); } result.success(true); break;
            case "portalReload": if (portal != null) portal.reload(); result.success(true); break;
            case "portalBack": result.success(portal != null && portal.back()); break;
            case "portalVisible": portalVisible = Boolean.TRUE.equals(call.arguments); if (portal != null) portal.visible(portalVisible); result.success(true); break;
            case "portalForget": CookieManager.getInstance().removeAllCookies(null); CookieManager.getInstance().flush(); result.success(true); break;
            case "pickFile":
                if (waitingFile != null) { result.error("io", "Scelta del file già aperta", null); break; }
                waitingFile = result;
                try { startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"), PICK_FILE); }
                catch (RuntimeException e) { waitingFile = null; result.error("io", "Impossibile aprire i file del telefono", null); }
                break;
            default: result.notImplemented();
        }
    }

    /** Esegue fuori dallo schermo e restituisce il risultato sul thread principale. */
    private void run(ExecutorService on, MethodChannel.Result result, Callable<Object> job) {
        on.execute(() -> {
            try { Object o = job.call(); main.post(() -> result.success(o)); }
            catch (Exception e) {
                String m = cancelled ? "Annullato" : e instanceof IOException && e.getMessage() != null ? e.getMessage() : "Errore: " + e;
                main.post(() -> result.error(cancelled ? "cancelled" : "io", m, null));
            }
        });
    }

    private AimClient.Progress progress(String kind) {
        final int[] last = {-1};
        return (done, total) -> {
            int p = total > 0 ? (int) (done * 100 / total) : 0;
            if (p == last[0]) return;
            last[0] = p;
            Map<String, Object> m = new HashMap<>(); m.put("kind", kind); m.put("done", done); m.put("total", total);
            main.post(() -> channel.invokeMethod("progress", m));
        };
    }

    // ------------------------------------------------------------------ Wi-Fi del MyChron

    private Object connect(String ssid, String bssid, boolean current) throws Exception {
        releaseWifi();
        ConnectivityManager cm = (ConnectivityManager) getSystemService(Context.CONNECTIVITY_SERVICE);
        Network net = current ? currentAim(cm) : request(cm, ssid, bssid);
        if (cancelled) { releaseWifi(); throw new IOException("Annullato"); }
        try {
            aim = new AimClient(new AimClient.Net() {
                @Override public Socket tcp() throws IOException { return net.getSocketFactory().createSocket(); }
                @Override public DatagramSocket udp() throws IOException { DatagramSocket u = new DatagramSocket(); net.bindSocket(u); return u; }
            }, AIM_HOST, 2000, 36002);
        } catch (IOException e) {
            releaseWifi(); throw new IOException("Il MyChron non risponde: tienilo acceso e chiudi Race Studio sugli altri dispositivi");
        }
        try {
            List<Map<String, Object>> o = new ArrayList<>();
            for (AimClient.Session s : aim.list()) {
                Map<String, Object> m = new HashMap<>();
                m.put("name", s.name); m.put("size", s.size); m.put("recorded", s.recorded); m.put("laps", s.laps); m.put("track", s.track);
                o.add(m);
            }
            return o;
        } catch (IOException e) { releaseWifi(); throw new IOException("Elenco dei turni interrotto: avvicina il telefono al kart e riprova"); }
    }

    private Network request(ConnectivityManager cm, String ssid, String bssid) throws Exception {
        WifiManager wm = (WifiManager) getApplicationContext().getSystemService(Context.WIFI_SERVICE);
        if (wm != null && !wm.isWifiEnabled()) throw new IOException("Accendi il Wi-Fi del telefono");
        WifiNetworkSpecifier.Builder b = new WifiNetworkSpecifier.Builder().setSsid(ssid);
        if (bssid != null && !bssid.isEmpty()) b.setBssid(MacAddress.fromString(bssid));
        NetworkRequest q = new NetworkRequest.Builder().addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET).setNetworkSpecifier(b.build()).build();
        CountDownLatch done = new CountDownLatch(1);
        Network[] got = {null};
        ConnectivityManager.NetworkCallback cb = new ConnectivityManager.NetworkCallback() {
            @Override public void onAvailable(Network n) { got[0] = n; done.countDown(); }
            @Override public void onUnavailable() { done.countDown(); }
            @Override public void onLost(Network n) { AimClient c = aim; if (c != null) c.close(); }
        };
        wifiHold = cb;
        cm.requestNetwork(q, cb, main, 60000);          // comprende il tempo per confermare la finestra di Android
        for (int i = 0; i < 130 && !cancelled; i++) if (done.await(500, TimeUnit.MILLISECONDS)) break;
        if (got[0] == null) { releaseWifi(); throw new IOException("MyChron non trovato: accendilo, attiva il suo Wi-Fi e avvicinati"); }
        return got[0];
    }

    /** Usa il Wi-Fi scelto a mano nelle impostazioni del telefono, se è quello di un MyChron. */
    @SuppressWarnings("deprecation")
    private Network currentAim(ConnectivityManager cm) throws IOException {
        for (Network n : cm.getAllNetworks()) {
            NetworkCapabilities c = cm.getNetworkCapabilities(n); LinkProperties l = cm.getLinkProperties(n);
            if (c == null || l == null || !c.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) continue;
            for (LinkAddress a : l.getLinkAddresses()) {
                InetAddress i = a.getAddress();
                if (i instanceof Inet4Address && i.getHostAddress().startsWith("10.0.0.")) return n;
            }
        }
        throw new IOException("Il telefono non è collegato al Wi-Fi di un MyChron");
    }

    private void releaseWifi() {
        AimClient c = aim; aim = null;
        if (c != null) c.close();
        ConnectivityManager.NetworkCallback h = wifiHold; wifiHold = null;
        if (h != null) try { ((ConnectivityManager) getSystemService(Context.CONNECTIVITY_SERVICE)).unregisterNetworkCallback(h); } catch (RuntimeException ignored) { }
    }

    // ------------------------------------------------------------------ ricerca delle reti

    private void scan(MethodChannel.Result result) {
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            if (waitingPermission != null) { result.error("io", "Richiesta già aperta", null); return; }
            waitingPermission = result;
            requestPermissions(new String[]{Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION}, ASK_LOCATION);
            return;
        }
        run(webThread, result, this::scanNow);
    }

    @SuppressWarnings({"deprecation", "MissingPermission"})
    private Object scanNow() throws Exception {
        WifiManager wm = (WifiManager) getApplicationContext().getSystemService(Context.WIFI_SERVICE);
        LocationManager lm = (LocationManager) getSystemService(Context.LOCATION_SERVICE);
        if (wm == null || !wm.isWifiEnabled()) throw new IOException("Accendi il Wi-Fi del telefono");
        if (lm != null && !lm.isLocationEnabled()) throw new IOException("Accendi la posizione: Android la richiede per vedere le reti Wi-Fi vicine");
        wm.startScan();
        Thread.sleep(3500);
        Map<String, Map<String, Object>> best = new HashMap<>();
        for (ScanResult s : wm.getScanResults()) {
            if (s.SSID == null || s.SSID.isEmpty()) continue;
            Map<String, Object> old = best.get(s.SSID);
            if (old != null && (Integer) old.get("level") >= s.level) continue;
            Map<String, Object> m = new HashMap<>(); m.put("ssid", s.SSID); m.put("bssid", s.BSSID); m.put("level", s.level);
            best.put(s.SSID, m);
        }
        return new ArrayList<>(best.values());
    }

    @Override
    public void onRequestPermissionsResult(int code, String[] permissions, int[] grants) {
        super.onRequestPermissionsResult(code, permissions, grants);
        if (code != ASK_LOCATION || waitingPermission == null) return;
        MethodChannel.Result r = waitingPermission; waitingPermission = null;
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED) run(webThread, r, this::scanNow);
        else r.error("permission", "Senza il permesso Posizione precisa Android non mostra le reti vicine. Puoi scrivere il nome a mano.", null);
    }

    // ------------------------------------------------------------------ file dal telefono

    @Override
    protected void onActivityResult(int code, int res, Intent data) {
        super.onActivityResult(code, res, data);
        if (code == PortalView.PICK) { if (portal != null) portal.picked(res == Activity.RESULT_OK ? data : null); return; }
        if (code != PICK_FILE || waitingFile == null) return;
        MethodChannel.Result r = waitingFile; waitingFile = null;
        Uri u = res == Activity.RESULT_OK && data != null ? data.getData() : null;
        if (u == null) { r.success(null); return; }
        run(webThread, r, () -> copy(u));
    }

    private Object copy(Uri u) throws IOException {
        String name = "turno";
        try (Cursor c = getContentResolver().query(u, new String[]{OpenableColumns.DISPLAY_NAME}, null, null, null)) {
            if (c != null && c.moveToFirst() && c.getString(0) != null) name = c.getString(0);
        }
        File dir = new File(getFilesDir(), "turni/manuali"); dir.mkdirs();
        File f = new File(dir, System.currentTimeMillis() + "_" + name.replaceAll("[^A-Za-z0-9._-]", "_"));
        long n = 0;
        try (InputStream i = getContentResolver().openInputStream(u); OutputStream o = new FileOutputStream(f)) {
            if (i == null) throw new IOException("File non leggibile");
            byte[] b = new byte[16384];
            for (int k; (k = i.read(b)) > 0; ) { n += k; if (n > 40L * 1024 * 1024) { f.delete(); throw new IOException("File troppo grande"); } o.write(b, 0, k); }
        }
        Map<String, Object> m = new HashMap<>(); m.put("name", name); m.put("path", f.getAbsolutePath()); m.put("size", n);
        return m;
    }

    @Override
    protected void onPause() { if (portal != null) portal.visible(false); super.onPause(); }

    @Override
    protected void onResume() { super.onResume(); if (portal != null && portalVisible) portal.visible(true); }

    @Override
    protected void onDestroy() {
        cancelled = true; releaseWifi(); aimThread.shutdown(); webThread.shutdown();
        super.onDestroy();
    }
}
