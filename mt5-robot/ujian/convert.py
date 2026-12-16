import re,sys
src=open(sys.argv[1]).read()
out=[]
for line in src.split('\n'):
    if line.startswith('#property') or line.startswith('#include'): continue
    if re.match(r'^input group',line): continue
    line=re.sub(r'^input\s+','',line)
    # local dynamic arrays: "MqlRates r[];" / "double ef[], es[];"
    m=re.match(r'^(\s*)(double|MqlRates)\s+((?:\w+\[\]\s*,?\s*)+);\s*$',line)
    if m:
        names=re.findall(r'(\w+)\[\]',m.group(3))
        line=m.group(1)+'Arr<%s> %s;'%(m.group(2),', '.join(names))
    out.append(line)
code='\n'.join(out)
protos=[]
for m in re.finditer(r'^(int|double|bool|void|string)\s+(\w+)\(([^)]*)\)',code,flags=re.M):
    protos.append('%s %s(%s);'%(m.group(1),m.group(2),m.group(3)))
# insert prototypes after globals block (before first function) -> simplest: after the '#define PAT_BARS' arrays
code=re.sub(r'^((?:int|double|bool|void|string)\s+\w+\()([^)]*=[^)]*)\)', lambda m: m.group(1)+re.sub(r'\s*=\s*[^,]+','',m.group(2))+')', code, flags=re.M)
idx=code.index('double Body(int i)')
code=code[:idx]+'\n'.join(protos)+'\n'+code[idx:]
print('#include "mql5stub.h"\n'+code)
