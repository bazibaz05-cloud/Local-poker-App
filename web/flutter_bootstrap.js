{{flutter_js}}
{{flutter_build_config}}

// Tout vient de l'hôte de la table : aucun fichier n'est pris sur Internet.
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: 'canvaskit/',
    canvasKitVariant: 'full',
    fontFallbackBaseUrl: 'fonts/',
  },
  onEntrypointLoaded: async (engine) => {
    const app = await engine.initializeEngine();
    document.getElementById('attente').remove();
    await app.runApp();
  },
}).catch((error) => {
  console.error(error);
  document.getElementById('etat').textContent =
    'Le jeu ne se charge pas. Vérifiez le Wi-Fi, puis rechargez la page.';
});
