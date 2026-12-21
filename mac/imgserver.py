#!/usr/bin/env python3
"""LOCALLLM1 画像サーバー。標準ライブラリだけで動く。
画像1枚ごとに sd を起動し、終わったら終了させてメモリを空ける。"""
import json, os, re, secrets, subprocess, sys, tempfile, threading, time, unicodedata, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.environ.get('LOCALLLM1_ROOT') or os.path.dirname(os.path.abspath(__file__))
PORT = int(os.environ.get('IMG_PORT', '18081'))
LLM = 'http://127.0.0.1:%s' % os.environ.get('PORT', '18080')
WAIT = int(os.environ.get('IMG_WAIT', '45'))
SD = os.path.join(ROOT, 'engine', 'sd-e4c50f1', 'sd')
MODEL = os.path.join(ROOT, 'models', 'sd-turbo-q8_0.gguf')
with open(os.path.join(ROOT, 'api-key.txt')) as f:
    KEY = f.read().strip()
if not KEY:
    sys.exit('api-key.txt が空です。')
SIZES = {'512x512', '512x768', '768x512'}
ORIGIN = re.compile(r'https://satoshibjj\.github\.io|http://(127\.0\.0\.1|localhost):\d+|https://[a-z0-9.-]+\.ts\.net')

# 未成年を性的に描く指示だけは受け付けない。
MINOR = re.compile(r"\b(child(ren)?|kids?|minors?|underage|teen(s|age|ager|agers)?|(little|young|school) ?(girl|boy)s?|toddlers?|bab(y|ies)|infants?|pre-?teens?|loli(ta|con)?|shota(con)?|(1[0-7]|[1-9])[ -]?(yo|years?[ -]old))\b"
                   r"|子供|子ども|こども|児童|未成年|幼女|幼児|少女|少年|ロリ|ショタ|小学生|中学生|高校生|女子高生|赤ちゃん|園児")
SEXUAL = re.compile(r"\b(nud(e|es|ity)|naked|nsfw|sex(y|ual|ually)?|porn\w*|erotic\w*|hentai|topless|undress\w*|lingerie|underwear|panties|bikini|breasts?|nipples?|genital\w*|seductive\w*|lewd)\b"
                    r"|裸|全裸|ヌード|エロ|性的|セックス|ポルノ|下着|水着|胸を|乳首|性器|脱い|脱が")


def blocked(p):
    p = unicodedata.normalize('NFKC', p).lower()
    return bool(MINOR.search(p) and SEXUAL.search(p))


jobs, lock, running = {}, threading.Lock(), threading.Lock()


def free_llm(job):
    """文章AIが休止してメモリを空けるまで待つ（上限 WAIT 秒）。"""
    end = time.time() + WAIT
    while time.time() < end and not job['stop']:
        try:
            q = urllib.request.Request(LLM + '/props', headers={'Authorization': 'Bearer ' + KEY})
            with urllib.request.urlopen(q, timeout=3) as r:
                if json.load(r).get('is_sleeping') is not False:
                    return
        except (OSError, ValueError):
            return
        time.sleep(1)


def work(job):
    with running:
        out = None
        try:
            job['state'] = 'memory'
            free_llm(job)
            if job['stop']:
                return
            w, h = job['size'].split('x')
            fd, out = tempfile.mkstemp(suffix='.png')
            os.close(fd)
            d = os.path.dirname(SD)
            env = dict(os.environ, DYLD_LIBRARY_PATH=d, GGML_METAL_PATH_RESOURCES=d)
            cmd = [SD, '-m', MODEL, '-p', job['prompt'], '-o', out, '-W', w, '-H', h, '--steps', str(job['steps']),
                   '--cfg-scale', '1', '--sampling-method', 'euler_a', '--prediction', 'eps', '-s', str(job['seed']), '--diffusion-fa']
            if job['size'] != '512x512':
                cmd.append('--vae-tiling')
            with tempfile.TemporaryFile() as log:
                with lock:
                    if job['stop']:
                        return
                    job['proc'] = subprocess.Popen(cmd, cwd=d, env=env, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT)
                    job['state'] = 'drawing'
                try:
                    code = job['proc'].wait(900)
                except subprocess.TimeoutExpired:
                    job['proc'].kill()
                    job['proc'].wait()
                    code = '時間切れ'
                log.seek(0)
                tail = log.read()[-1500:].decode('utf-8', 'replace')
            with open(out, 'rb') as f:
                png = f.read()
            if job['stop']:
                return
            if code == 0 and png.startswith(b'\x89PNG'):
                job.update(png=png, state='done')
            else:
                print(tail, flush=True)
                job.update(state='error', error='画像を作れませんでした（%s）\n%s' % (code, tail[-400:]))
        except Exception as e:
            job.update(state='error', error='画像を作れませんでした：%s' % e)
        finally:
            if job['stop']:
                job['state'] = 'stopped'
            if out and os.path.exists(out):
                os.remove(out)


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def reply(self, code, body=b'', kind='application/json'):
        if not isinstance(body, bytes):
            body = json.dumps(body, ensure_ascii=False).encode()
        self.send_response(code)
        o = self.headers.get('Origin', '')
        if ORIGIN.fullmatch(o):
            self.send_header('Access-Control-Allow-Origin', o)
            self.send_header('Access-Control-Allow-Headers', 'Authorization, Content-Type')
            self.send_header('Access-Control-Allow-Methods', 'GET, POST, DELETE')
            self.send_header('Access-Control-Allow-Private-Network', 'true')
        self.send_header('Vary', 'Origin')
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Content-Type', kind)
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def ok(self):
        if secrets.compare_digest(self.headers.get('Authorization', '').encode('latin-1', 'replace'), ('Bearer ' + KEY).encode()):
            return True
        self.reply(401, {'error': '合言葉が違います。'})
        return False

    def do_OPTIONS(self):
        self.reply(204)

    def job(self):
        m = re.fullmatch(r'/jobs/([0-9a-f]{16})(/png)?', self.path)
        j = jobs.get(m[1]) if m else None
        if not j:
            self.reply(404, {'error': '画像が見つかりません。'})
            return None, None
        return j, m[2]

    def do_GET(self):
        if not self.ok():
            return
        if self.path == '/status':
            return self.reply(200, {'ready': os.path.exists(SD) and os.path.exists(MODEL)})
        j, png = self.job()
        if not j:
            return
        if png:
            return self.reply(200, j['png'], 'image/png') if j['png'] else self.reply(409, {'error': 'まだできていません。'})
        self.reply(200, {k: j[k] for k in ('state', 'error', 'seed')})

    def do_DELETE(self):
        if not self.ok():
            return
        j, _ = self.job()
        if not j:
            return
        with lock:
            j['stop'] = True
            if j['proc'] and j['proc'].poll() is None:
                j['proc'].terminate()
        self.reply(200, {})

    def do_POST(self):
        if not self.ok():
            return
        try:
            n = int(self.headers.get('Content-Length', 0))
            if self.path != '/jobs' or not 0 < n <= 20000:
                raise ValueError
            q = json.loads(self.rfile.read(n))
            prompt, size, steps = str(q['prompt']).strip()[:2000], q.get('size', '512x512'), int(q.get('steps', 4))
            source = str(q.get('source', ''))[:4000]
            if not prompt or size not in SIZES or not 1 <= steps <= 8:
                raise ValueError
        except (ValueError, KeyError, TypeError, AttributeError):
            return self.reply(400, {'error': '指示の形が正しくありません。'})
        if blocked(prompt + '\n' + source):
            return self.reply(422, {'error': '未成年を性的に描く画像は作れません。'})
        i = secrets.token_hex(8)
        j = dict(prompt=prompt, size=size, steps=steps, seed=secrets.randbelow(2**31), state='waiting', error='', png=None, proc=None, stop=False)
        with lock:
            for old in list(jobs)[:-9]:
                if jobs[old]['state'] in ('done', 'error', 'stopped'):
                    del jobs[old]
            jobs[i] = j
        threading.Thread(target=work, args=(j,), daemon=True).start()
        self.reply(200, {'id': i})


if __name__ == '__main__':
    ThreadingHTTPServer(('127.0.0.1', PORT), H).serve_forever()
