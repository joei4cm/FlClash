//! quickjs-ng's regression scripts for the memory errors of RUSTSEC-2026-0709, through the
//! entry a module's script takes.

use super::{request_invocation, rig, run};

const ASSERT: &str = r#"
function assert(...pair) {
  const [actual, expected] = pair.length > 1 ? pair : [pair[0], true];
  if (!Object.is(actual, expected)) throw new Error(`got ${String(actual)}, expected ${String(expected)}`);
}
"#;

async fn passes(script: &str) {
    let source = format!(
        "{ASSERT}\n(async () => {{\n{script}\n}})().then(() => 'passed', String).then((body) => $done({{ body }}));"
    );
    let result = run(&rig(), &source, request_invocation()).await.unwrap();
    let outcome = result.body.unwrap_or_default();
    assert_eq!(String::from_utf8_lossy(&outcome), "passed");
}

/// quickjs-ng b15a5f1, `tests/bug1907.js`.
#[tokio::test]
async fn clearing_a_map_or_set_survives_an_iterator_that_goes_with_a_record() {
    passes(
        r#"
        {
          const m = new Map([["a", 0], ["b", 0]]);
          let it = m.keys();
          it.next();
          it.next();
          m.delete("b");
          m.set("a", it);
          it = null;
          m.clear();
          assert(m.size, 0);
        }
        {
          const s = new Set();
          let h = {};
          s.add(h);
          s.add("b");
          let it = s.values();
          it.next();
          it.next();
          s.delete("b");
          h.it = it;
          h = it = null;
          s.clear();
          assert(s.size, 0);
        }
        {
          const m = new Map([["a", 0], ["b", 1], ["c", 2], ["d", 3]]);
          let it = m.entries();
          it.next();
          it.next();
          m.delete("b");
          m.delete("c");
          m.set("a", it);
          it = null;
          m.clear();
          assert(m.size, 0);
        }
        {
          const m = new Map([["a", 1], ["b", 2]]);
          const it = m.keys();
          assert(it.next().value, "a");
          m.clear();
          assert(it.next().done);
          m.set("c", 3);
          assert(m.size, 1);
        }
        "#,
    )
    .await;
}

/// quickjs-ng b3f3934, `tests/finalization-registry-unregister.js`.
#[tokio::test]
async fn unregistering_survives_a_held_value_that_is_another_entrys_target() {
    passes(
        r#"
        {
          const registry = new FinalizationRegistry(() => {});
          const token = {}, first = {};
          let second = {};
          registry.register(first, second, token);
          registry.register(second, 42, token);
          second = undefined;
          assert(registry.unregister(token), true);
          assert(registry.unregister(token), false);
        }
        {
          const registry = new FinalizationRegistry(() => {});
          const token = {}, first = {};
          let a = {}, b = {}, c = Symbol("c");
          registry.register(first, a, token);
          registry.register(a, b, token);
          registry.register(b, c, token);
          registry.register(c, 42, token);
          a = b = c = undefined;
          assert(registry.unregister(token), true);
          assert(registry.unregister(token), false);
        }
        {
          const registry = new FinalizationRegistry(() => {});
          const token = {}, other = {}, first = {};
          let second = {};
          registry.register(first, second, token);
          registry.register(second, 42, other);
          second = undefined;
          assert(registry.unregister(token), true);
          assert(registry.unregister(other), false);
          const third = {};
          registry.register(third, 42, other);
          assert(registry.unregister(other), true);
        }
        "#,
    )
    .await;
}

/// quickjs-ng 9520aeb, `tests/bug1910.js`; a script has no `gc()`, so cyclic garbage brings the
/// collector.
#[tokio::test]
async fn a_generator_lives_as_long_as_what_its_prologue_captured() {
    passes(
        r#"
        const gc = () => {
          for (let i = 0; i < 50000; i++) { const o = { a: 1, b: 2 }; o.self = o; }
        };
        const constructors = [function* () {}.constructor, async function* () {}.constructor];
        for (const ctor of constructors) {
          let args;
          await (async function () {
            const g = ctor("leak", "self", "leak(arguments); self = yield 1; yield 2;");
            const it = g((a) => { args = a; }, 0);
            await it.next();
            await it.next(it);
          })();
          gc();
          const it = args[1];
          assert(typeof it, "object");
          assert(typeof it.next, "function");
        }
        for (const ctor of constructors) {
          let leaked, ref;
          (function () {
            const gen = ctor("leak", "a = leak(() => this)", "yield 1;");
            const o = { tag: "this" };
            ref = new WeakRef(o);
            o.g = gen.call(o, (f) => { leaked = f; });
          })();
          gc();
          assert(ref.deref() !== undefined);
          assert(leaked().tag, "this");
          assert(typeof leaked().g.next, "function");
        }
        {
          let leaked, ref;
          (function () {
            function* gen(a = (leaked = () => arguments)) {}
            const g = gen(undefined, 2);
            const args = leaked();
            ref = new WeakRef(args);
            args.g = g;
          })();
          gc();
          assert(ref.deref() !== undefined);
          assert(leaked().length, 2);
        }
        {
          let leaked, ref;
          (function () {
            function* gen(a = (leaked = () => this)) {}
            const o = {};
            ref = new WeakRef(o);
            o.g = gen.call(o);
          })();
          leaked = null;
          gc();
          assert(ref.deref(), undefined);
        }
        "#,
    )
    .await;
}

/// quickjs-ng 691775b, `tests/eval-closure-var-limit.js`.
#[tokio::test]
async fn a_direct_eval_that_sees_too_many_variables_is_a_syntax_error() {
    passes(
        r#"
        const n = 32768;
        const inner = Function("a,".repeat(n - 1) + "a",
          "return function(" + "a,".repeat(1000) + "z," + "a,".repeat(n - 1002) + "a" +
          ") { return eval('z'); }")();
        let threw;
        try { inner(); } catch (e) { threw = e; }
        assert(threw instanceof SyntaxError);
        assert((function (z) { return eval("z"); })(42), 42);
        "#,
    )
    .await;
}

/// quickjs-ng 4589fdb, `tests/bug1908.js`.
#[tokio::test]
async fn a_direct_eval_in_a_parameter_list_that_binds_no_name_runs() {
    passes(
        r#"
        var outer = 42, seen;
        var f = ({} = eval("1")) => 1;
        assert(f(), 1);
        assert(f({}), 1);
        class C { m([] = eval("[]")) { return 2; } }
        assert(new C().m(), 2);
        function g({} = eval("1")) { return 3; }
        assert(g(), 3);
        var h = (...[{} = eval("1")]) => 4;
        assert(h(), 4);
        var k = ({} = eval(...["1"])) => 5;
        assert(k(), 5);
        var r = ({} = eval("seen = outer + 1")) => seen;
        assert(r(), 43);
        function t({} = eval("seen = this.v + new.target.length")) {}
        t.prototype.v = 10;
        new t();
        assert(seen, 10);
        var n = (a, {} = eval("a")) => a;
        assert(n(6), 6);
        const names = Array.from({ length: 65534 }, (_, i) => "_" + i.toString(36));
        const compile = (count) => {
          try {
            return typeof (0, eval)(`(() => { 'use strict'; var ${names.slice(0, count).join(",")}; { let z = 7; return eval('z'); } })`);
          } catch (e) {
            return e;
          }
        };
        assert(compile(65533), "function");
        assert(compile(65534) instanceof SyntaxError);
        "#,
    )
    .await;
}

/// quickjs-ng 16ae782, `tests/atom-string-slice.js`.
#[tokio::test]
async fn a_long_substring_used_as_a_key_ends_where_it_was_cut() {
    passes(
        r#"
        {
          const parent = "0".repeat(1999) + "1" + "7".repeat(1000);
          const slice = parent.substring(0, 2000);
          const holder = { [slice]: 1 };
          const desc = Symbol(slice).description;
          assert(desc.length, 2000);
          assert(desc === slice);
          assert(parseFloat(desc), 1);
          assert(parseInt(desc, 10), 1);
          assert(Number(desc), 1);
          assert(BigInt(desc), 1n);
          assert(Object.keys(holder)[0] === slice);
          assert(parseFloat(Object.keys(holder)[0]), 1);
        }
        {
          const parent = "k".repeat(1500) + "0".repeat(1100) + "5" + "9".repeat(900);
          const slice = parent.substring(1500, 2601);
          const sym = Symbol.for(slice);
          assert(Symbol.keyFor(sym) === slice);
          assert(parseFloat(sym.description), 5);
          const o = { [slice]: 1 };
          assert(o[parent.substring(1500, 2601)], 1);
          assert(parseFloat(Object.keys(o)[0]), 5);
        }
        {
          const wide = ("\u0431".repeat(1999) + "1" + "7".repeat(1000)).substring(0, 2000);
          const o = { [wide]: 1 };
          assert(Symbol(wide).description === wide);
          assert(Object.keys(o)[0].length, 2000);
          assert(o[wide], 1);
        }
        "#,
    )
    .await;
}
