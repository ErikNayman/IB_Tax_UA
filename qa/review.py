"""HUGS Tax 2027.1 — real Safari smoke test with synthetic IBKR statements.
Run on macOS with Safari Remote Automation enabled: python3 safari.py
The test uses a temporary Safari WebDriver session, not a regular user profile.
"""
import os, io, json, subprocess, time, urllib.request, urllib.error, zipfile, base64
from contextlib import contextmanager

URL = os.getenv('TEST_URL','https://eriknayman.github.io/IB_Tax_UA/')
BASE = 'http://127.0.0.1:4444'

def request(path, payload=None, method=None):
    data = json.dumps(payload).encode() if payload is not None else None
    req = urllib.request.Request(BASE+path, data=data, method=method, headers={'Content-Type':'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=140) as res:
            return json.load(res)['value']
    except urllib.error.HTTPError as ex:
        raise RuntimeError(ex.read().decode()[:1000]) from ex

@contextmanager
def session():
    driver = subprocess.Popen(['/usr/bin/safaridriver', '-p', '4444'])
    try:
        for _ in range(450):
            if driver.poll() is not None:
                raise RuntimeError('SafariDriver stopped')
            try:
                request('/status')
                break
            except urllib.error.URLError:
                time.sleep(.2)
        info = request('/session', {'capabilities':{'alwaysMatch':{'browserName':'Safari','platformName':'iOS','safari:useSimulator':True,'safari:deviceUDID':os.environ['UDID']}}})
        print('Safari',info['capabilities']['browserVersion'])
        prefix = '/session/'+info['sessionId']
        try:
            yield prefix
        finally:
            request(prefix, method='DELETE')
    finally:
        driver.terminate()
        driver.wait(timeout=10)

header = 'Trades,Header,Asset Category,Currency,Symbol,Date/Time,Quantity,T. Price,Proceeds,Comm/Fee,Code,Realized P/L\n'
a = 'Trades,Data,Stocks,USD,ABC,2024-01-02,10,100,-1000,-10,O,0\n'
b = 'Trades,Data,Stocks,USD,ABC,2025-05-05,10,110,-1100,-10,O,0\n'
s = 'Trades,Data,Stocks,USD,ABC,2026-01-15,-15,120,1800,-15,C,220\n'

def run(prefix):
    def js(script,*args):
        return request(prefix+'/execute/sync',dict(script=script,args=list(args)))
    def body():
        return ' '.join(js('return document.body.innerText').split())
    def check(value, name):
        if not value:
            raise AssertionError(name+' '+body()[:1000])
        print('PASS',name)
    def wait(condition):
        for _ in range(220):
            if js('return Boolean('+condition+')'):
                return
            time.sleep(.2)
        raise RuntimeError(condition+' '+body()[:900])
    def upload(target, rows):
        js("""const el=document.getElementById(arguments[0]),dt=new DataTransfer();
        arguments[1].forEach((t,i)=>dt.items.add(new File([t],i+'.csv',{type:'text/csv'})));
        el.files=dt.files;el.dispatchEvent(new Event('change'));""", target,[header+x for x in rows])
        wait("document.getElementById('confirmCSV')")
        check(js("return +document.getElementById('receivedCount').textContent")==len(rows),"iOS count")
        js("document.getElementById('confirmCSV').click()")
        wait("document.querySelector('#content') && !document.querySelector('.progress')")
    request(prefix+'/url', {'url':URL})
    wait("document.body.innerText.includes('2027.1')")
    print(js("return navigator.userAgent"))
    check(js("return navigator.userAgent.includes('iPhone')"),"iPhone Safari")
    print(js("return [innerWidth,innerHeight,devicePixelRatio]"))
    js("year(2026)")
    upload('csv',[s])
    check('Закриття без достатнього лота' in body(),'missing purchase')
    upload('extra',[b])
    check('Залишок 10' in body(),'insufficient quantity')
    upload('extra',[a+b])
    check('Збіги вилучено · 1' in body(),'overlap')
    check('3549,49' in body().replace(' ',''),'NBU + FIFO total')
    js("go(4)")
    print(body()[:800])
    check('100%' in body() and all(v in body() for v in ['38.0144','41.7091','43.1236']),'three NBU dates')
    js("requestRefresh();document.querySelector('.panel .primary').click()")
    wait("document.querySelector('#fxmsg')")
    print(body()[:600])
    check('3 із 3' in body(),'NBU refresh')
    js("go(1);openGroup(3)")
    check('10 шт.' in body() and '5 шт.' in body(),'two closing lots')
    js("openGroup(5)")
    check('5 шт.' in body(),'remaining five shares')
    js("home()")
    upload('csv',[b,s,a])
    check('3549,49' in body().replace(' ',''),'unordered multi-file import')
    js("go(4)")
    check('кеш' in body(),'NBU cache')
    js("""home();const el=document.getElementById('csv'),dt=new DataTransfer();
    dt.items.add(new File([arguments[0]],'a.csv'));dt.items.add(new File([arguments[0]],'b.csv'));el.files=dt.files;el.dispatchEvent(new Event('change'))""",header+a)
    wait("document.getElementById('confirmCSV')")
    js("""document.querySelector('[data-remove]').click();
    for(const t of Array.from(arguments)){document.getElementById('pasteMore').click();document.getElementById('addText').value=t;document.getElementById('addReport').click()}""",header+b,header+s)
    check(js("return document.getElementById('receivedCount').textContent")=='3','review removal and two additions')
    js("document.getElementById('confirmCSV').click()")
    wait("document.querySelector('#content') && !document.querySelector('.progress')")
    check('3549,49' in body().replace(' ',''),'iOS recovered FIFO')
    js("home();year(2027);sample()")
    wait("document.querySelector('#content')")
    check('129707,64' in body().replace(' ',''),'2027 demo')
    for page in range(8):
        js('go(arguments[0])',page)
        if page==5:
            wait("document.querySelector('#result').innerText.includes('2028')")
        check(js('return document.documentElement.scrollWidth<=document.documentElement.clientWidth'),'layout '+str(page))
    js("""go(0);window.qaFiles=[];
    const original=HTMLAnchorElement.prototype.click;
    HTMLAnchorElement.prototype.click=function(){
      if(!this.download)return original.call(this);
      fetch(this.href).then(r=>r.blob()).then(blob=>{
        const reader=new FileReader();
        reader.onload=()=>window.qaFiles.push([this.download,reader.result.split(',')[1]]);
        reader.readAsDataURL(blob);
      });
    };exportsMenu();document.querySelector('.panel .primary').click()""")
    wait('window.qaFiles.length')
    name,data=js('return window.qaFiles[0]')
    with zipfile.ZipFile(io.BytesIO(base64.b64decode(data))) as book:
        check(name.endswith('.xlsx') and book.testzip() is None and len([k for k in book.namelist() if k.startswith('xl/worksheets/sheet')])>=7,'Excel blob')
    js("exportCsvF1AndOps(F)")
    wait('window.qaFiles.length>=3')
    check(js("return window.qaFiles.filter(([n,d])=>n.endsWith('.csv')&&d.length>20).length>=2"),'CSV blobs')
    print('All Safari checks passed')

if __name__=='__main__':
    with session() as prefix:
        run(prefix)
