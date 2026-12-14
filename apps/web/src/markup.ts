import { icons } from "./icons";

export function logo(compact = false): string {
  return `
    <span class="brand">
      <svg class="brand-mark" viewBox="0 0 32 32" aria-hidden="true">
        <rect x="3" y="7" width="18" height="18" rx="5.5" fill="currentColor"/>
        <rect x="12.5" y="7" width="16.5" height="18" rx="5.5" fill="none" stroke="currentColor" stroke-width="2.4"/>
      </svg>
      ${compact ? "" : '<span class="brand-word">TANDEM</span>'}
    </span>
  `;
}

export function splashTemplate(): string {
  return `
    <div class="splash">
      ${logo()}
      <p>Reconectando con tu sala…</p>
    </div>
  `;
}

export function homeTemplate(relayMode = false): string {
  return `
    <div class="home">
      <header class="topbar">
        <a class="brand-link" href="./" aria-label="Tandem">${logo()}</a>
        <div class="topbar-actions">
          ${relayMode ? relayPill() : ""}
          <span class="pill checking" id="service-pill">
            <span class="dot"></span>
            <span id="service-text">Comprobando servicio…</span>
          </span>
          <button class="ghost-button" id="open-settings" type="button">
            ${icons.settings}<span>Ajustes</span>
          </button>
        </div>
      </header>

      <main class="hero">
        <div class="hero-copy">
          <p class="eyebrow">Watch together. Anywhere.</p>
          <h1>Mira juntos.<br />En cualquier lugar.</h1>
          <p class="lede">
            Abre Tandem en el navegador y entra en la pantalla compartida desde
            macOS o Windows. Sin instalar nada, con un código privado.
          </p>
        </div>
        <div class="hero-actions">
          <button class="action-card" id="open-create" type="button">
            <span class="action-icon">${icons.plus}</span>
            <span class="action-body">
              <strong>Crear una sala</strong>
              <span>Comparte tu pantalla como anfitrión.</span>
            </span>
            <span class="action-arrow">${icons.arrowRight}</span>
          </button>
          <button class="action-card" id="open-join" type="button">
            <span class="action-icon">${icons.link}</span>
            <span class="action-body">
              <strong>Unirse con un código</strong>
              <span>Entra como espectador desde cualquier equipo.</span>
            </span>
            <span class="action-arrow">${icons.arrowRight}</span>
          </button>
        </div>
      </main>

      <section class="facts">
        <div class="fact"><strong>Sala privada</strong><span>Código de 8 caracteres y límite de participantes.</span></div>
        <div class="fact"><strong>Sin registro</strong><span>Solo necesitas un nombre visible.</span></div>
        <div class="fact"><strong>Chat y voz</strong><span>Mensajes en directo y micrófono opcional.</span></div>
      </section>

      <footer class="footer">
        <span>Tandem Web</span>
        <span>Pantalla y audio sujetos a los permisos del navegador.</span>
      </footer>
    </div>

    <dialog class="dialog" id="create-dialog">
      <form class="dialog-card" id="create-form" novalidate>
        <header class="dialog-head">
          <h2>Crear una sala</h2>
          <button type="button" class="icon-button" data-close="create-dialog" aria-label="Cerrar">${icons.close}</button>
        </header>
        <label class="field">
          <span>Tu nombre</span>
          <input id="create-name" maxlength="40" autocomplete="nickname" placeholder="Tu nombre" required />
        </label>
        <label class="field">
          <span>Nombre de la sala <em>opcional</em></span>
          <input id="create-room-name" maxlength="60" placeholder="Sala privada" />
        </label>
        <p class="form-error" id="create-error" hidden></p>
        <button class="primary-button" id="create-submit" type="submit">Crear sala</button>
        <p class="fine-print">Serás el anfitrión y podrás compartir tu pantalla. Recibirás un código privado para invitar.</p>
      </form>
    </dialog>

    <dialog class="dialog" id="join-dialog">
      <form class="dialog-card" id="join-form" novalidate>
        <header class="dialog-head">
          <h2>Unirse a una sala</h2>
          <button type="button" class="icon-button" data-close="join-dialog" aria-label="Cerrar">${icons.close}</button>
        </header>
        <label class="field">
          <span>Código de invitación</span>
          <input class="code-input" id="join-code" maxlength="12" placeholder="ABCD-2345" autocomplete="off" autocapitalize="characters" autocorrect="off" spellcheck="false" required />
        </label>
        <label class="field">
          <span>Tu nombre</span>
          <input id="join-name" maxlength="40" autocomplete="nickname" placeholder="Tu nombre" required />
        </label>
        <p class="form-error" id="join-error" hidden></p>
        <button class="primary-button" id="join-submit" type="submit">Unirse a la sala</button>
        <p class="fine-print">Entrarás como espectador. El anfitrión controla la transmisión y puede finalizar la sala.</p>
      </form>
    </dialog>

    <dialog class="dialog" id="settings-dialog">
      <div class="dialog-card">
        <header class="dialog-head">
          <h2>Ajustes</h2>
          <button type="button" class="icon-button" data-close="settings-dialog" aria-label="Cerrar">${icons.close}</button>
        </header>
        <label class="field">
          <span>Tu nombre</span>
          <input id="settings-name" maxlength="40" autocomplete="nickname" placeholder="Tu nombre" />
        </label>
        <label class="field">
          <span>Dirección del servidor</span>
          <input id="settings-server" autocomplete="off" autocapitalize="off" autocorrect="off" spellcheck="false" placeholder="https://api.ejemplo.com" />
        </label>
        <p class="field-hint">Déjala vacía para usar el mismo origen que esta web. En desarrollo se usa el proxy local de Vite.</p>
        <p class="form-error" id="settings-error" hidden></p>
        <div class="dialog-actions">
          <button class="ghost-button" id="settings-test" type="button">Probar conexión</button>
          <button class="primary-button" id="settings-save" type="button">Guardar</button>
        </div>
        <p class="fine-print">Si esta web se sirve desde otro dominio, añade ese origen a CORS_ORIGINS en el servidor.</p>
      </div>
    </dialog>
  `;
}

function relayPill(): string {
  return `
    <span id="relay-pill" class="pill relay-pill" title="Modo diagnóstico: la conexión multimedia fuerza TURN (ICE relay). Usa ?relay=0 para desactivarlo.">
      TURN forzado
    </span>
  `;
}

export function roomTemplate(isHost: boolean, relayMode = false): string {
  return `
    <div class="room ${isHost ? "is-host" : "is-viewer"}">
      <header class="room-topbar">
        <span class="brand-link" aria-label="Tandem">${logo()}</span>
        <div class="room-heading">
          <h1 id="room-title">Sala privada</h1>
          <p id="room-meta">Anfitrión: —</p>
        </div>
        <div class="room-badges">
          ${relayMode ? relayPill() : ""}
          <span class="pill role-pill" id="role-pill">${isHost ? "Anfitrión" : "Espectador"}</span>
          <span class="pill checking" id="connection-pill">
            <span class="dot"></span>
            <span id="connection-text">Conectando…</span>
          </span>
          <button class="ghost-button host-only" id="invite-button" type="button">
            ${icons.link}<span>Invitar</span>
          </button>
        </div>
      </header>

      <main class="room-main">
        <section class="stage-column">
          <div class="stage" id="stage">
            <video id="stage-video" autoplay playsinline hidden></video>
            <div class="stage-empty" id="stage-empty">
              <span class="stage-empty-icon">${icons.screen}</span>
              <p id="stage-empty-text">${isHost ? "Comparte tu pantalla para empezar." : "Esperando la transmisión del anfitrión…"}</p>
            </div>
            <button class="audio-banner" id="audio-banner" type="button" hidden>
              ${icons.volume}<span>Activar audio</span>
            </button>
          </div>

          <div class="controls">
            <button class="control-button" id="mic-button" type="button">
              ${icons.mic}<span>Micrófono</span>
            </button>
            <button class="control-button" id="sound-button" type="button">
              ${icons.volume}<span>Sonido</span>
            </button>
            <label class="volume-control">
              <span class="sr-only">Volumen</span>
              <input id="volume" type="range" min="0" max="100" step="1" value="100" />
            </label>
            <button class="control-button host-only" id="share-button" type="button">
              ${icons.screen}<span>Compartir pantalla</span>
            </button>
            <span class="controls-spacer"></span>
            <button class="control-button danger" id="leave-button" type="button">
              ${icons.exit}<span>${isHost ? "Finalizar sala" : "Salir"}</span>
            </button>
          </div>

          <p class="share-hint host-only" id="share-hint" hidden>
            El audio del sistema depende del navegador: Chrome o Edge en Windows pueden incluirlo;
            en macOS suele limitarse al audio de una pestaña.
          </p>
        </section>

        <aside class="side-panel">
          <div class="tabs" role="tablist">
            <button class="tab active" id="tab-chat" type="button" role="tab" aria-selected="true">Chat</button>
            <button class="tab" id="tab-people" type="button" role="tab" aria-selected="false">
              Personas <span class="count" id="people-count">1</span>
            </button>
          </div>

          <section class="chat-panel" id="chat-panel" role="tabpanel">
            <div class="messages" id="messages" aria-live="polite">
              <p class="empty-note" id="chat-empty">Aún no hay mensajes.</p>
            </div>
            <form class="chat-form" id="chat-form">
              <input id="chat-input" maxlength="500" placeholder="Escribe un mensaje…" autocomplete="off" enterkeyhint="send" />
              <button class="send-button" type="submit" aria-label="Enviar mensaje">${icons.send}</button>
            </form>
          </section>

          <section class="people-panel" id="people-panel" role="tabpanel" hidden>
            <ul class="people-list" id="people-list"></ul>
          </section>
        </aside>
      </main>

      <div class="room-overlay" id="room-overlay" hidden>
        <div class="overlay-card">
          <h2 id="overlay-title">Sesión finalizada</h2>
          <p id="overlay-message"></p>
          <button class="primary-button" id="overlay-home" type="button">Volver al inicio</button>
        </div>
      </div>

      <dialog class="dialog" id="invite-dialog">
        <div class="dialog-card">
          <header class="dialog-head">
            <h2>Invitar a la sala</h2>
            <button type="button" class="icon-button" data-close="invite-dialog" aria-label="Cerrar">${icons.close}</button>
          </header>
          <p class="dialog-copy">Comparte este código o enlace. La otra persona puede entrar desde el navegador o desde la app de Tandem.</p>
          <div class="invite-code" id="invite-code">————</div>
          <label class="field">
            <span>Enlace web</span>
            <div class="copy-row">
              <input id="invite-web-link" readonly />
              <button class="icon-button" id="copy-web-link" type="button" aria-label="Copiar enlace">${icons.copy}</button>
            </div>
          </label>
          <div class="dialog-actions">
            <button class="ghost-button" id="copy-code" type="button">${icons.copy}<span>Copiar código</span></button>
            <button class="primary-button" id="close-invite" type="button">Listo</button>
          </div>
        </div>
      </dialog>
    </div>
  `;
}
