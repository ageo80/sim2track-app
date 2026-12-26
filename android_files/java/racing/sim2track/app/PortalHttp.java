package racing.sim2track.app;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.Map;

/** Richieste al portale. Il certificato HTTPS viene verificato e i reindirizzamenti non vengono seguiti: il codice dispositivo non finisce altrove. */
final class PortalHttp {
    static final class Reply { int code; String body = ""; }

    static Reply send(String method, String url, Map<String, String> headers, String text, File file, AimClient.Progress progress) throws IOException {
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        try {
            c.setRequestMethod(method);
            c.setInstanceFollowRedirects(false);
            c.setConnectTimeout(15000);
            c.setReadTimeout(file != null ? 180000 : 45000);     // dopo l'invio il portale analizza il turno
            c.setUseCaches(false);
            c.setRequestProperty("User-Agent", "Sim2Track-App/1.0 (Android)");
            for (Map.Entry<String, String> h : headers.entrySet()) if (h.getValue() != null && !h.getValue().isEmpty()) c.setRequestProperty(h.getKey(), clean(h.getValue()));
            if (file != null) {
                long total = file.length(), done = 0;
                c.setDoOutput(true); c.setFixedLengthStreamingMode(total);
                byte[] b = new byte[16384];
                try (InputStream f = new FileInputStream(file); OutputStream o = c.getOutputStream()) {
                    for (int n; (n = f.read(b)) > 0; ) { o.write(b, 0, n); done += n; if (progress != null) progress.on(done, total); }
                }
            } else if (text != null) {
                byte[] b = text.getBytes(StandardCharsets.UTF_8);
                c.setDoOutput(true); c.setFixedLengthStreamingMode(b.length);
                try (OutputStream o = c.getOutputStream()) { o.write(b); }
            }
            Reply r = new Reply(); r.code = c.getResponseCode();
            InputStream i = r.code >= 400 ? c.getErrorStream() : c.getInputStream();
            if (i != null) try (InputStream s = i) {
                ByteArrayOutputStream o = new ByteArrayOutputStream(); byte[] b = new byte[16384];
                for (int n; (n = s.read(b)) > 0 && o.size() < 8 * 1024 * 1024; ) o.write(b, 0, n);
                r.body = new String(o.toByteArray(), StandardCharsets.UTF_8);
            }
            return r;
        } finally { c.disconnect(); }
    }

    /** Negli header HTTP viaggiano solo caratteri semplici: gli accenti diventano lettere, niente a capo. */
    static String clean(String s) {
        String d = java.text.Normalizer.normalize(s, java.text.Normalizer.Form.NFD);
        StringBuilder o = new StringBuilder();
        for (int i = 0; i < d.length(); i++) { char k = d.charAt(i); if (k == '\n' || k == '\r' || k == '\t') o.append(' '); else if (k == '\u2019') o.append('\''); else if (k >= 32 && k < 127) o.append(k); }
        return o.toString().trim();
    }
}
