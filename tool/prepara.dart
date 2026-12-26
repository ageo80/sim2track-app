// Crea la cartella android/ con la versione di Flutter installata e ci mette dentro i file dell'app.
// Uso, dalla cartella del progetto:  dart run tool/prepara.dart
import 'dart:io';

void copyDir(Directory from, Directory to) {
  to.createSync(recursive: true);
  for (final e in from.listSync()) {
    final name = e.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
    if (e is Directory) {
      copyDir(e, Directory('${to.path}/$name'));
    } else if (e is File) {
      e.copySync('${to.path}/$name');
    }
  }
}

Never stop(String m) {
  stderr.writeln('ERRORE: $m');
  exit(1);
}

Future<void> main() async {
  if (!File('pubspec.yaml').existsSync() || !Directory('android_files').existsSync()) stop('esegui il comando dalla cartella sim2track_app');
  final tmp = Directory.systemTemp.createTempSync('s2t_');
  try {
    stdout.writeln('Creo il progetto Android...');
    final r = await Process.run('flutter', ['create', '--platforms=android', '--org', 'racing.sim2track', '--project-name', 'app', '${tmp.path}/app'], runInShell: true);
    if (r.exitCode != 0) stop('flutter create non riuscito\n${r.stdout}\n${r.stderr}');
    final android = Directory('android');
    if (android.existsSync()) android.deleteSync(recursive: true);
    copyDir(Directory('${tmp.path}/app/android'), android);

    const main = 'android/app/src/main';
    for (final d in ['$main/kotlin', '$main/java']) {
      if (Directory(d).existsSync()) Directory(d).deleteSync(recursive: true);
    }
    copyDir(Directory('android_files/java'), Directory('$main/java'));
    copyDir(Directory('android_files/res'), Directory('$main/res'));
    File('android_files/AndroidManifest.xml').copySync('$main/AndroidManifest.xml');

    // Android 10 è il minimo: prima non esiste il collegamento dedicato al Wi-Fi del MyChron
    final gradle = ['android/app/build.gradle.kts', 'android/app/build.gradle'].map(File.new).firstWhere((f) => f.existsSync(), orElse: () => stop('build.gradle non trovato'));
    final text = gradle.readAsStringSync();
    final done = text.replaceFirst(RegExp(r'minSdk(Version)?\s*=?\s*flutter\.minSdkVersion'), 'minSdk = 29');
    if (done == text) stop('minSdk non trovato in ${gradle.path}: impostalo a 29 a mano');
    if (!done.contains('racing.sim2track.app')) stop('identificativo Android inatteso in ${gradle.path}');
    gradle.writeAsStringSync(done);
    stdout.writeln('Fatto. Ora: flutter build apk --release');
  } finally {
    tmp.deleteSync(recursive: true);
  }
}
