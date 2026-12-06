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
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  // Při každém (i opakovaném) připojení se pošle token ovládajícího.
  params: () => ({_csrf_token: csrfToken, op: localStorage.getItem(TOKEN_KEY)}),
  hooks: {...colocatedHooks, ...Hooks},
})

topbar.config({barColors: {0: "#1f5fbf"}, shadowColor: "rgba(0, 0, 0, .3)"})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

liveSocket.connect()
window.liveSocket = liveSocket
