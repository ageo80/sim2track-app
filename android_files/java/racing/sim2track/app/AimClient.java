package racing.sim2track.app;

import java.io.ByteArrayOutputStream;
import java.io.Closeable;
import java.io.EOFException;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.io.PushbackInputStream;
import java.net.DatagramPacket;
import java.net.DatagramSocket;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.net.SocketTimeoutException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Lettura dei turni da AiM MyChron via Wi-Fi: TCP 2000 per i dati, UDP 36002 per restare collegati.
 * Stesso protocollo di aim_protocol.h del Pit-Pad. Non dipende da Android: si prova anche su PC.
 */
final class AimClient implements Closeable {
    /** Crea i socket sulla rete del MyChron (su Android il telefono resta anche su internet). */
    interface Net {
        Socket tcp() throws IOException;
        DatagramSocket udp() throws IOException;
    }
    interface Progress { void on(long done, long total); }

    static final class Session {
        final String name, track, recorded;   // recorded: AAAA-MM-GG HH:MM:SS, vuoto se la data non è leggibile
        final long size;
        final int laps;
        Session(String name, long size, String recorded, int laps, String track) {
            this.name = name; this.size = size; this.recorded = recorded; this.laps = laps; this.track = track;
        }
    }

    private static final int MAX_FRAME = 512 * 1024;
    private static final long MAX_FILE = 64L * 1024 * 1024;
    private static final Pattern DATE = Pattern.compile("(\\d{1,2})/(\\d{1,2})/(\\d{2,4})");
    private static final Pattern HOUR = Pattern.compile("(\\d{1,2}):(\\d{1,2}):(\\d{1,2})");

    private final Socket tcp;
    private final PushbackInputStream in;
    private final OutputStream out;
    private volatile boolean closed;
    private boolean sumTrusted;     // la somma di controllo vale dopo averne vista almeno una corretta

    AimClient(Net net, String host, int tcpPort, int udpPort) throws IOException {
        tcp = net.tcp();
        try {
            tcp.setTcpNoDelay(true);
            tcp.connect(new InetSocketAddress(host, tcpPort), 5000);
            in = new PushbackInputStream(new java.io.BufferedInputStream(tcp.getInputStream(), 65536), 1);
            out = tcp.getOutputStream();
            keepAlive(net, host, udpPort);
            send("STCP", new byte[]{0, 0, 0, 0, 6, 8, 0, 0});
            receive(4000);
        } catch (IOException e) { close(); throw e; }
    }

    private void keepAlive(final Net net, final String host, final int port) {
        Thread t = new Thread(() -> {
            byte[] m = "aim-ka".getBytes(StandardCharsets.US_ASCII);
            try (DatagramSocket u = net.udp()) {
                InetAddress a = InetAddress.getByName(host);
                while (!closed) {
                    try { u.send(new DatagramPacket(m, m.length, a, port)); } catch (IOException ignored) { }
                    Thread.sleep(1000);
                }
            } catch (IOException | InterruptedException ignored) { }
        }, "mychron-keepalive");
        t.setDaemon(true); t.start();
    }

    private void send(String tag, byte[] body) throws IOException {
        byte[] t = tag.getBytes(StandardCharsets.US_ASCII), f = new byte[12 + body.length + 8];
        int n = body.length, sum = 0, p = 12 + n;
        f[0] = '<'; f[1] = 'h'; System.arraycopy(t, 0, f, 2, 4); put32(f, 6, n); f[11] = '>';
        System.arraycopy(body, 0, f, 12, n);
        for (byte b : body) sum += b & 255;
        f[p] = '<'; System.arraycopy(t, 0, f, p + 1, 4); f[p + 5] = (byte) sum; f[p + 6] = (byte) (sum >> 8); f[p + 7] = '>';
        out.write(f); out.flush();
    }

    private byte[] receive(int timeoutMs) throws IOException {
        long end = System.nanoTime() + timeoutMs * 1000000L;
        tcp.setSoTimeout(timeoutMs);
        int prev = 0, b;
        while (true) {                              // allineamento all'inizio del blocco "<h"
            if ((b = in.read()) < 0) throw new EOFException("Collegamento chiuso dal MyChron");
            if (prev == '<' && b == 'h') break;
            prev = b;
            if (System.nanoTime() > end) throw new SocketTimeoutException("Il MyChron non risponde");
        }
        byte[] h = exact(10);
        long len = le32(h, 4);
        if (len > MAX_FRAME) throw new IOException("Blocco non valido");
        byte[] body = exact((int) len);
        // Chiusura del blocco: '<' tag somma '>'. Se manca si prosegue, come nel firmware.
        tcp.setSoTimeout(150);
        try { b = in.read(); } catch (SocketTimeoutException e) { return body; }
        if (b < 0) return body;
        if (b != '<') { in.unread(b); return body; }
        tcp.setSoTimeout(1500);
        byte[] t = exact(7);
        int sum = 0;
        for (byte x : body) sum += x & 255;
        if ((sum & 0xffff) == ((t[4] & 255) | (t[5] & 255) << 8)) { sumTrusted = true; return body; }
        if (sumTrusted) throw new IOException("Dati corrotti nel collegamento");
        return body;
    }

    private byte[] exact(int n) throws IOException {
        byte[] r = new byte[n];
        for (int g = 0; g < n; ) {
            int k = in.read(r, g, n - g);
            if (k < 0) throw new EOFException("Collegamento interrotto");
            g += k;
        }
        return r;
    }

    private interface Sink { void write(byte[] b, int off, int len) throws IOException; }

    private long transfer(int op, int sub, String path, long hint, Sink sink, Progress progress) throws IOException {
        byte[] q = new byte[64];
        q[8] = (byte) op; q[9] = (byte) (op >> 8); q[10] = (byte) sub; q[11] = (byte) (sub >> 8); q[24] = 1;
        if (path != null) { byte[] p = path.getBytes(StandardCharsets.US_ASCII); if (p.length > 31) throw new IOException("Nome del turno troppo lungo"); System.arraycopy(p, 0, q, 32, p.length); }
        send("STNC", q);
        receive(6000);
        byte[] info = receive(6000);
        if (info.length < 20) throw new IOException("Risposta non valida dal MyChron");
        long total = le32(info, 16), rx = 0;
        if (total == 0) total = hint;
        if (total <= 0 || total > MAX_FILE) throw new IOException("Dimensione del turno non valida");
        while (rx < total) {
            if (closed) throw new IOException("Annullato");
            byte[] ack = new byte[4]; put32(ack, 0, rx);
            send("STCP", ack);
            byte[] b = receive(10000);
            if (b.length <= 4) throw new IOException("Il MyChron ha interrotto l'invio");
            int n = (int) Math.min(b.length - 4, total - rx);
            sink.write(b, 4, n); rx += n;
            if (progress != null) progress.on(rx, total);
        }
        return total;
    }

    /** Turni sul MyChron, dal più recente. */
    List<Session> list() throws IOException {
        ByteArrayOutputStream o = new ByteArrayOutputStream();
        transfer(0x24, 2, null, 0, o::write, null);
        return parse(new String(o.toByteArray(), StandardCharsets.ISO_8859_1));
    }

    /** Scarica un turno. Il file compare solo se è arrivato tutto. */
    void download(String name, long size, File dst, Progress progress) throws IOException {
        if (!safe(name)) throw new IOException("Nome del turno non valido");
        if (dst.length() == size && size > 0) return;      // già scaricato, mancava solo l'invio
        File tmp = new File(dst.getPath() + ".tmp");
        try {
            long got;
            try (FileOutputStream f = new FileOutputStream(tmp)) { got = transfer(2, 4, "1:/mem/" + name, size, f::write, progress); f.getFD().sync(); }
            if (tmp.length() != got) throw new IOException("Memoria del telefono piena");
            if (dst.exists() && !dst.delete() || !tmp.renameTo(dst)) throw new IOException("File non salvato");
        } finally { if (tmp.exists()) tmp.delete(); }
    }

    static boolean safe(String n) { return n.length() > 0 && n.length() <= 24 && n.indexOf('/') < 0 && n.indexOf('\\') < 0 && !n.startsWith("."); }

    static List<Session> parse(String csv) {
        List<Session> r = new ArrayList<>();
        int i = csv.indexOf("name,size");
        if (i < 0) return r;
        String[] rows = csv.substring(i).replace("\0", "").split("\r?\n");
        for (int k = 1; k < rows.length; k++) {
            String[] c = rows[k].split(",", -1);
            if (c.length < 2) continue;
            String name = c[0].trim(); long size; int laps = 0;
            try { size = Long.parseLong(c[1].trim()); } catch (NumberFormatException e) { continue; }
            try { if (c.length > 4) laps = Integer.parseInt(c[4].trim()); } catch (NumberFormatException ignored) { }
            if (!safe(name) || size <= 0) continue;
            r.add(new Session(name, size, when(c.length > 2 ? c[2] : "", c.length > 3 ? c[3] : ""), laps, c.length > 5 ? c[5].trim() : ""));
        }
        // l'ordine cambia da un modello all'altro: decide la data, non la posizione
        Collections.sort(r, (a, b) -> b.recorded.compareTo(a.recorded));
        return r;
    }

    /** Nell'elenco il MyChron scrive GG/MM/AAAA. */
    static String when(String date, String hour) {
        Matcher d = DATE.matcher(date.trim()), h = HOUR.matcher(hour.trim());
        if (!d.matches()) return "";
        int g = Integer.parseInt(d.group(1)), m = Integer.parseInt(d.group(2)), y = Integer.parseInt(d.group(3)), hh = 12, mm = 0, ss = 0;
        if (y < 100) y += 2000;
        if (g < 1 || g > 31 || m < 1 || m > 12 || y < 2010 || y > 2099) return "";
        if (h.matches()) {
            hh = Integer.parseInt(h.group(1)); mm = Integer.parseInt(h.group(2)); ss = Integer.parseInt(h.group(3));
            if (hh > 23 || mm > 59 || ss > 59) { hh = 12; mm = ss = 0; }
        }
        return String.format(Locale.ROOT, "%04d-%02d-%02d %02d:%02d:%02d", y, m, g, hh, mm, ss);
    }

    private static long le32(byte[] b, int o) { return (b[o] & 255L) | (b[o + 1] & 255L) << 8 | (b[o + 2] & 255L) << 16 | (b[o + 3] & 255L) << 24; }
    private static void put32(byte[] b, int o, long v) { for (int i = 0; i < 4; i++) b[o + i] = (byte) (v >> 8 * i); }

    @Override public void close() { closed = true; try { tcp.close(); } catch (IOException ignored) { } }
}
