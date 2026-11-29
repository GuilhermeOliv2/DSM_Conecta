// Contagens do painel em tempo real (RF19). Sem dependencias: roda no navegador
// e no Node, onde e testada com `node --test`.

function criarContador(janelaMs) {
  const ultimaVez = new Map();
  const categorias = {};
  const origens = {};
  let total = 0;
  let presencas = 0;

  return {
    registrar(evento, agoraMs) {
      ultimaVez.set(evento.session_id, agoraMs);
      total += 1;
      categorias[evento.category] = (categorias[evento.category] || 0) + 1;
      origens[evento.origin] = (origens[evento.origin] || 0) + 1;
      if (evento.category === "presenca") presencas += 1;
    },
    ativos(agoraMs) {
      for (const [sessao, vez] of ultimaVez) {
        if (agoraMs - vez > janelaMs) ultimaVez.delete(sessao);
      }
      return ultimaVez.size;
    },
    total: () => total,
    presencas: () => presencas,
    porCategoria: () => ({ ...categorias }),
    porOrigem: () => ({ ...origens }),
  };
}

function interpretarMensagem(texto) {
  try {
    const evento = JSON.parse(texto);
    if (evento && typeof evento === "object" && typeof evento.session_id === "string") {
      return evento;
    }
  } catch (erro) {
    // mensagens que nao sao JSON (como o status "offline") sao ignoradas
  }
  return null;
}

if (typeof module !== "undefined") {
  module.exports = { criarContador, interpretarMensagem };
} else {
  window.Contagem = { criarContador, interpretarMensagem };
}
