// MikroKalkulator - liczenie bez eval (ten sam plik w wersji na komputer i na tablet Startax).
// Kolejnosc jak w szkole: nawiasy, potegi (^), pierwiastek (√), mnozenie/dzielenie, dodawanie/odejmowanie.
// Procent: "200+10%" = 220, "200*10%" = 20, "50%" = 0.5.

function tokens(s) {
    var out = [], i = 0
    s = String(s).replace(/×/g, "*").replace(/÷/g, "/").replace(/−/g, "-").replace(/,/g, ".").replace(/\s+/g, "")
    while (i < s.length) {
        var c = s[i]
        if (/[0-9.]/.test(c)) {
            var j = i
            while (j < s.length && /[0-9.]/.test(s[j])) j++
            var num = s.slice(i, j)
            if ((num.match(/\./g) || []).length > 1 || num === ".") throw "Zla liczba"
            out.push({ t: "n", v: parseFloat(num) })
            i = j
        } else if ("+-*/^()%√".indexOf(c) >= 0) {
            out.push({ t: c }); i++
        } else throw "Nieznany znak: " + c
    }
    return out
}

function evaluate(expr) {
    var tk = tokens(expr), p = 0
    function peek() { return tk[p] }
    function eat(t) { if (tk[p] && tk[p].t === t) { p++; return true } return false }
    // wyrazenie: suma skladnikow; procent przy +/- liczy sie od tego, co juz jest
    function sum() {
        var v = product()
        for (;;) {
            if (peek() && (peek().t === "+" || peek().t === "-")) {
                var op = tk[p++].t
                var r = product(true)
                var add = r.pct ? v * r.v / 100 : r.v
                v = op === "+" ? v + add : v - add
            } else return v
        }
    }
    function product(allowPct) {
        var r = unary()
        var v = r.v, pct = r.pct
        for (;;) {
            var t = peek()
            if (t && (t.t === "*" || t.t === "/")) {
                p++
                var b = unary()
                var bv = b.pct ? b.v / 100 : b.v
                if (pct) { v = v / 100; pct = false }
                if (t.t === "/" && bv === 0) throw "Nie dziel przez zero"
                v = t.t === "*" ? v * bv : v / bv
            } else if (t && (t.t === "(" || t.t === "√")) {
                // 2(3+4) albo 2√9 = mnozenie
                var c = power()
                v = (pct ? v / 100 : v) * (c.pct ? c.v / 100 : c.v); pct = false
            } else break
        }
        if (allowPct) return { v: v, pct: pct }
        return pct ? v / 100 : v
    }
    function power() {
        var b = atom()
        if (eat("^")) {
            var e = unary()
            var ev = e.pct ? e.v / 100 : e.v
            return { v: Math.pow(b.pct ? b.v / 100 : b.v, ev), pct: false }
        }
        return b
    }
    // minus przed potega: -3^2 = -(3^2) = -9
    function unary() {
        if (eat("-")) { var a = unary(); return { v: -a.v, pct: a.pct } }
        if (eat("+")) return unary()
        return power()
    }
    function atom() {
        if (eat("√")) {
            var r = atom()
            var x = r.pct ? r.v / 100 : r.v
            if (x < 0) throw "Pierwiastek z ujemnej"
            return { v: Math.sqrt(x), pct: false }
        }
        return postfix()
    }
    function postfix() {
        var v
        if (eat("(")) {
            v = sum()
            if (!eat(")")) throw "Brakuje nawiasu )"
        } else if (peek() && peek().t === "n") {
            v = tk[p++].v
        } else throw "Niedokonczone dzialanie"
        var pct = false
        while (eat("%")) { if (pct) v = v / 100; pct = true }
        return { v: v, pct: pct }
    }
    if (!tk.length) return 0
    // automatycznie domknij nawiasy
    var open = 0
    for (var k = 0; k < tk.length; k++) { if (tk[k].t === "(") open++; else if (tk[k].t === ")") open-- }
    while (open-- > 0) tk.push({ t: ")" })
    var res = sum()
    if (p < tk.length) throw "Cos tu nie pasuje"
    if (!isFinite(res)) throw "Za duza liczba"
    return res
}

// ladny wynik: bez bledow zaokraglen (0.1+0.2), z przecinkiem
function format(v) {
    if (Math.abs(v) >= 1e15 || (Math.abs(v) < 1e-9 && v !== 0)) return v.toExponential(6).replace(".", ",")
    var s = String(parseFloat(v.toPrecision(12)))
    var parts = s.split(".")
    parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, " ")
    return parts.join(",")
}
