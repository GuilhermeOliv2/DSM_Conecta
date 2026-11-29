const test = require("node:test");
const assert = require("node:assert");
const { criarContador, interpretarMensagem } = require("./contagem.js");

const MIN = 60 * 1000;

function evento(sessao, categoria = "interacao", origem = "app") {
  return { session_id: sessao, category: categoria, origin: origem };
}

test("conta sessoes diferentes dentro da janela", () => {
  const c = criarContador(5 * MIN);
  c.registrar(evento("a"), 0);
  c.registrar(evento("b"), 1000);

  assert.strictEqual(c.ativos(2000), 2);
});

test("a mesma sessao varias vezes conta uma vez so", () => {
  const c = criarContador(5 * MIN);
  c.registrar(evento("a"), 0);
  c.registrar(evento("a"), 1000);
  c.registrar(evento("a"), 2000);

  assert.strictEqual(c.ativos(3000), 1);
});

test("sessao sem evento ha mais que a janela deixa de ser ativa", () => {
  const c = criarContador(5 * MIN);
  c.registrar(evento("a"), 0);
  c.registrar(evento("b"), 4 * MIN);

  assert.strictEqual(c.ativos(6 * MIN), 1);
});

test("novo evento renova a sessao e ela continua ativa", () => {
  const c = criarContador(5 * MIN);
  c.registrar(evento("a"), 0);
  c.registrar(evento("a"), 4 * MIN);

  assert.strictEqual(c.ativos(8 * MIN), 1);
});

test("total e contagem por categoria e por origem", () => {
  const c = criarContador(5 * MIN);
  c.registrar(evento("a", "quiz"), 0);
  c.registrar(evento("b", "quiz"), 0);
  c.registrar(evento("c", "sensor", "totem"), 0);

  assert.strictEqual(c.total(), 3);
  assert.deepStrictEqual(c.porCategoria(), { quiz: 2, sensor: 1 });
  assert.deepStrictEqual(c.porOrigem(), { app: 2, totem: 1 });
});

test("presencas contam so a categoria presenca", () => {
  const c = criarContador(5 * MIN);
  c.registrar(evento("a", "presenca"), 0);
  c.registrar(evento("b", "presenca"), 0);
  c.registrar(evento("c", "quiz"), 0);

  assert.strictEqual(c.presencas(), 2);
});

test("interpretar mensagem valida devolve o evento", () => {
  const texto = JSON.stringify(evento("a"));

  assert.strictEqual(interpretarMensagem(texto).session_id, "a");
});

test("interpretar texto que nao e json devolve null", () => {
  assert.strictEqual(interpretarMensagem("offline"), null);
});

test("interpretar json sem session_id devolve null", () => {
  assert.strictEqual(interpretarMensagem('{"category":"quiz"}'), null);
});
