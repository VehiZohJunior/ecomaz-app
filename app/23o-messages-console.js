/* =====================================================================
   MESSAGES DE L'ÉQUIPE ECOMAZ À LA DIRECTION (01/12/2026)
   La console développeur (ConsoDevEcoMaZ, « 🎛️ Piloter → Message à la
   direction ») écrit à la direction d'une école. Le message s'affiche à la
   direction et à la fondation à la prochaine ouverture d'EcoMaZ, jusqu'à
   « J'ai lu ». Serveur : schema.sql section 140 (messages_console).
   ===================================================================== */
async function afficherMessagesConsole(){
  if(!['direction', 'fondation'].includes(ui.role)) return;
  try{
    const { data, error } = await sb.from('messages_console').select('id, titre, texte, created_at').is('lu_le', null).order('created_at', { ascending: true }).limit(5);
    if(error || !(data || []).length) return;
    setTimeout(() => {
      openModal('📣 Message de l’équipe EcoMaZ', `
        <div class="mc-liste">${data.map(m => `<article class="mc-message">
          <h3>${escapeHtml(m.titre)}</h3><p>${escapeHtml(m.texte).replace(/\n/g, '<br>')}</p>
          <small class="hint">Reçu le ${fmtDate(String(m.created_at).slice(0, 10))}</small></article>`).join('')}</div>
        <div class="form-actions"><button type="button" class="btn" onclick="marquerMessagesConsoleLus(['${data.map(m => m.id).join("','")}'])">J’ai lu</button></div>`);
    }, 600);
  }catch(_e){ /* pas bloquant */ }
}
async function marquerMessagesConsoleLus(ids){
  for(const id of ids){ try{ await sb.rpc('marquer_message_console_lu', { p_id: id }); }catch(_e){} }
  closeModal();
  toast('Merci, c’est noté');
}
