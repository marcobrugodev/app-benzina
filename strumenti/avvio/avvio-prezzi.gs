// CarburAuto: fa partire l'aggiornamento dei prezzi ogni mattina.
// Va incollato su script.google.com. GitHub da solo parte anche con ore di
// ritardo. La chiave NON va scritta qui: sta nelle proprietà dello script,
// con il nome GITHUB_TOKEN.

const LAVORO = 'https://api.github.com/repos/marcobrugodev/app-benzina/actions/workflows/dati.yml/dispatches';
const VERSIONE = 'https://marcobrugodev.github.io/app-benzina/versione.json';
const FUSO = 'Europe/Rome';

/** Da eseguire una volta sola: accende il controllo e fa un avvio di prova. */
function attiva() {
  avviaAggiornamento();
  ScriptApp.getProjectTriggers()
    .filter((t) => t.getHandlerFunction() === 'controlla')
    .forEach((t) => ScriptApp.deleteTrigger(t));
  ScriptApp.newTrigger('controlla').timeBased().everyMinutes(30).create();
  console.log('TUTTO OK: aggiornamento avviato, controllo automatico acceso.');
}

/** Parte da sola ogni 30 minuti; lavora solo tra le 8:50 e le 15 italiane. */
function controlla() {
  const adesso = new Date();
  const ora = Utilities.formatDate(adesso, FUSO, 'HH:mm');
  if (ora < '08:50' || ora >= '15:00') return;
  // Il file pubblicato al mattino porta la data del giorno prima.
  const ieri = Utilities.formatDate(new Date(adesso.getTime() - 24 * 3600 * 1000), FUSO, 'yyyy-MM-dd');
  const online = dataOnline(adesso);
  if (online !== null && online >= ieri) {
    console.log('Prezzi già aggiornati: ' + online);
    return;
  }
  avviaAggiornamento();
  console.log('Prezzi online: ' + online + '. Aggiornamento avviato.');
}

/** null se non si riesce a leggere: in quel caso si avvia lo stesso. */
function dataOnline(adesso) {
  try {
    const r = UrlFetchApp.fetch(VERSIONE + '?t=' + adesso.getTime(), { muteHttpExceptions: true });
    if (r.getResponseCode() !== 200) return null;
    return JSON.parse(r.getContentText()).data || null;
  } catch (e) {
    return null;
  }
}

function avviaAggiornamento() {
  const chiave = PropertiesService.getScriptProperties().getProperty('GITHUB_TOKEN');
  if (!chiave) throw new Error('Manca la proprietà GITHUB_TOKEN nelle impostazioni del progetto.');
  const r = UrlFetchApp.fetch(LAVORO, {
    method: 'post',
    contentType: 'application/json',
    headers: {
      Authorization: 'Bearer ' + chiave.trim(),
      Accept: 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
    },
    payload: JSON.stringify({ ref: 'main' }),
    muteHttpExceptions: true,
  });
  const esito = r.getResponseCode();
  if (esito === 401) throw new Error('GitHub 401: chiave sbagliata o scaduta.');
  if (esito === 403 || esito === 404) {
    throw new Error('GitHub ' + esito + ': alla chiave manca il repository app-benzina o il permesso Actions in scrittura.');
  }
  if (esito !== 200 && esito !== 204) throw new Error('GitHub ha risposto ' + esito + '.');
}
