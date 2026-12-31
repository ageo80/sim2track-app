# Centro del primo elemento dello schermo che contiene il testo indicato
import re, sys
s = open('prova/u.xml', encoding='utf8').read()
for n in re.findall(r'<node [^>]*>', s):
    if any(re.search(sys.argv[1], v) for v in re.findall(r' (?:text|content-desc|class|hint)="([^"]*)"', n)):
        a = list(map(int, re.findall(r'\d+', re.search(r'bounds="([^"]*)"', n)[1])))
        print((a[0] + a[2]) // 2, (a[1] + a[3]) // 2)
        break
