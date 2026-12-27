"""The price service. GET /prices lists the prices; POST /prices?fruit=apple&yuan=7 changes one and needs the password in X-Password.
SHOP_CITY and SHOP_PASSWORD are values from needs in box.json; botbox puts them into the environment."""
import http.server, json, os, pathlib, sqlite3, urllib.parse

DB = pathlib.Path(__file__).with_name("shop.db")      # made by init.sh


class Shop(http.server.BaseHTTPRequestHandler):
    def answer(self, code, data):
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.end_headers()
        self.wfile.write(json.dumps(data, ensure_ascii=False).encode())

    def do_GET(self):
        with sqlite3.connect(DB) as db:
            self.answer(200, {"city": os.environ["SHOP_CITY"], "unit": "yuan per kg", "prices": dict(db.execute("SELECT fruit, yuan FROM prices"))})

    def do_POST(self):
        if self.headers.get("X-Password") != os.environ["SHOP_PASSWORD"]:
            return self.answer(403, {"error": "wrong password"})
        q = dict(urllib.parse.parse_qsl(urllib.parse.urlsplit(self.path).query))
        with sqlite3.connect(DB) as db:
            db.execute("INSERT OR REPLACE INTO prices VALUES (?, ?)", (q["fruit"], float(q["yuan"])))
        self.do_GET()


# 127.0.0.1 is enough: the bots are in the same container, and ports in box.json opens it to this computer.
http.server.ThreadingHTTPServer(("127.0.0.1", 8900), Shop).serve_forever()
