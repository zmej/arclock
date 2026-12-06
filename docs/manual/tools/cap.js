// Nastaví prototyp do požadovaného stavu a nahlásí rozměry rámu zařízení pro ořez snímku.
window.addEventListener("load", () => {
  const q = new URLSearchParams(location.hash.slice(1));
  const W = { m: 390, t: 820, n: 1280 }[q.get("dev")], scene = q.get("scene");
  const T = n => { for (let i = 0; i < n; i++) tick(); };
  localStorage.removeItem("ac3-wf");
  setWidth(W);
  const team2 = Object.assign({}, BUILTIN[0], { id: "u-dve", builtin: false, name: "Krajský přebor – 2 řady", shifts: 2 });
  const para = Object.assign({}, BUILTIN[0], { id: "u-para", builtin: false, name: "Para terčová 40 s", spa: 40 });
  S.presets = [team2, para];
  S.operator = true;
  const qual = (set, period = 0) => { S.phase = "Q"; S.set = set; S.period = period; S.done = false; S.idle = "program"; };
  const SC = {
    zavod_idle: () => { S.activeId = "u-dve"; qual(7, 1); go("zavod"); },
    zavod_run: () => { S.activeId = "u-dve"; qual(7, 1); go("zavod"); ACT.startq(); T(10 + 37); },
    zavod_prep: () => { S.activeId = "u-dve"; qual(7, 1); go("zavod"); ACT.startq(); T(3); },
    zavod_pause: () => { S.activeId = "u-dve"; qual(7, 1); go("zavod"); ACT.startq(); T(10 + 37); ACT.pause(); },
    zavod_pos: () => { S.activeId = "u-dve"; qual(2, 1); go("zavod"); S.posOpen = true; },
    zavod_break: () => { qual(7); S.offerBreak = true; go("zavod"); },
    zavod_done: () => { S.phase = "Q"; S.set = 12; S.done = true; go("zavod"); },
    zavod_qso: () => { S.phase = "Q"; S.set = 12; S.done = true; S.qso = 1; go("zavod"); ACT.qso(); T(10 + 12); },
    dostrel: () => { qual(4); go("zavod"); ACT.dost(); ACT.dostset({ v: 60 }); },
    dostrel_run: () => { qual(4); go("zavod"); ACT.dost(); ACT.dostset({ v: 60 }); ACT.dostgo(); T(10 + 18); },
    prestavka: () => { go("prestavka"); },
    prestavka_run: () => { go("prestavka"); ACT.brkgo(); T(25); },
    elim: () => { S.activeE = "e-ind"; go("eliminace"); S.el.phase = "M"; S.el.set = 3; },
    elim_run: () => { S.activeE = "e-ind"; go("eliminace"); S.el.phase = "M"; S.el.set = 3; ACT.elgo(); T(10 + 31); },
    elim_train: () => { S.activeE = "e-team"; go("eliminace"); S.el.phase = "T"; S.el.set = 1; S.el.posOpen = true; },
    fin_idle: () => { S.activeF = "f-ind"; go("finale"); S.fi.set = 2; },
    fin_ind_run: () => { S.activeF = "f-ind"; go("finale"); ACT.figo(); T(10 + 6); ACT.fisw(); T(4); },
    fin_run: () => { S.activeF = "f-team"; go("finale"); ACT.figo(); T(10 + 47); ACT.fisw(); T(15); },
    predvolby: () => { go("predvolby"); S.pOpen = "u-para"; },
    predvolby_closed: () => { go("predvolby"); },
    editor_q: () => { S.edit = Object.assign({}, team2); go("editor"); },
    editor_e: () => { S.edit = Object.assign({}, BUILTIN[3], { id: null, builtin: false, name: "Eliminace týmy (kopie)" }); go("editor"); },
    nastaveni: () => { go("nastaveni"); },
    viewer_run: () => { S.activeId = "u-dve"; qual(7, 1); go("zavod"); ACT.startq(); T(10 + 37); S.operator = false; },
    viewer_fin: () => { S.activeF = "f-team"; go("finale"); ACT.figo(); T(10 + 47); ACT.fisw(); T(15); S.operator = false; },
    pin: () => { S.activeId = "u-dve"; qual(7, 1); go("zavod"); S.operator = false; ACT.pinopen(); S.pinIn.v = "56"; },
    pin_err: () => { S.activeId = "u-dve"; qual(7, 1); go("zavod"); S.operator = false; ACT.pinopen(); ["1", "2", "3", "4", "OK"].forEach(k => ACT.pinkey({ k })); },
    restart: () => { S.activeId = "u-dve"; qual(5, 1); go("zavod"); S.modal = "restart"; },
  };
  SC[scene]();
  clearInterval(iv); S.beep = null; render();
  // Rám se natáhne na celý obsah, aby se nic neořízlo.
  const css = document.createElement("style");
  css.textContent = `:root{--led-off:#131300!important} #proto{display:none!important} body{background:#fff!important}
    #frame{margin:0!important;max-width:none!important;height:auto!important;min-height:${q.get("h")}px!important;border-radius:14px}
    #app{height:auto!important;min-height:${q.get("h") - 4}px} #main{overflow:visible!important}
    #modal .box{max-height:none!important}`;
  document.head.appendChild(css);
  if (S.modal) { const f = document.getElementById("frame"); f.style.position = "relative"; document.getElementById("modal").style.position = "absolute"; f.appendChild(document.getElementById("modal")); }
  const r = document.getElementById("frame").getBoundingClientRect();
  console.log("BOUNDS " + [r.left, r.top, r.width, r.height].map(Math.round).join(" "));
});
