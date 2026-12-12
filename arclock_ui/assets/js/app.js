// Archery Clock gen3 – klient. Veškerá logika běží na serveru (LiveView);
// zde jen uložení oprávnění ovládat, zvuk pípnutí a ukazatel načítání.
import "phoenix_html"
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/arclock_ui"
import topbar from "../vendor/topbar"

const TOKEN_KEY = "arclock-op"
const SOUND_KEY = "arclock-sound"

let audio = null
function playBeeps({n, tone, gap}) {
  if (localStorage.getItem(SOUND_KEY) !== "1") return
  audio = audio || new AudioContext()
  const on = tone / 1000, off = gap / 1000
  for (let i = 0; i < n; i++) {
    const o = audio.createOscillator(), g = audio.createGain()
    o.frequency.value = 880
    o.connect(g); g.connect(audio.destination)
    const t = audio.currentTime + i * (on + off)
    o.start(t); o.stop(t + on)
  }
}

const Hooks = {
  // Rám aplikace: token ovládajícího a zvuk pípnutí.
  Clock: {
    mounted() {
      this.handleEvent("op-token", ({token}) => {
        if (token) localStorage.setItem(TOKEN_KEY, token)
        else localStorage.removeItem(TOKEN_KEY)
      })
      this.handleEvent("beep", playBeeps)
    }
  },
  // Zaškrtávátko „Pípání přehrávat i v tomto zařízení“ (volba jen pro toto zařízení).
  Sound: {
    mounted() {
      this.el.checked = localStorage.getItem(SOUND_KEY) === "1"
      this.el.addEventListener("change", () => {
        localStorage.setItem(SOUND_KEY, this.el.checked ? "1" : "0")
        if (this.el.checked) { audio = audio || new AudioContext(); audio.resume() }
      })
    }
  }
}

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
// Jen WebSocket, bez záložního long-pollingu: v síti časomíry WebSocket vždy
// funguje, ale pomalé první připojení přes Wi-Fi Pi (> 2,5 s) přepnulo prohlížeč
// na long-polling, který si pak pamatoval a rozhraní reagovalo se zpožděním.
const liveSocket = new LiveSocket("/live", Socket, {
  // Při každém (i opakovaném) připojení se pošle token ovládajícího.
  params: () => ({_csrf_token: csrfToken, op: localStorage.getItem(TOKEN_KEY)}),
  hooks: {...colocatedHooks, ...Hooks},
})

topbar.config({barColors: {0: "#1f5fbf"}, shadowColor: "rgba(0, 0, 0, .3)"})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

liveSocket.connect()
window.liveSocket = liveSocket

// Udržuje Wi-Fi klienta (notebook, telefon) vzhůru. Klient v úsporném režimu
// „spí“ a vestavěná Wi-Fi Pi mu mezitím rámce ztrácí; data pak dorazí až po
// sekundách, když klient sám něco odešle (měření v docs/firmware.md, kap. 9).
// Malá zpráva každých 250 ms ho probouzí. Heartbeat Phoenixu se na to nehodí:
// jeho interval je zároveň timeout a krátké zdržení by shodilo spojení.
setInterval(() => liveSocket.getSocket().ping(() => {}), 250)
