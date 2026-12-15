document.querySelectorAll('.command').forEach(block => {
  const code = block.querySelector('code');
  const button = block.querySelector('.copy');
  const next = block.nextElementSibling;
  const status = next && next.classList.contains('copy-status') ? next : null;

  if (code && button && navigator.clipboard?.writeText) {
    button.hidden = false;

    button.addEventListener('click', async () => {
      try {
        await navigator.clipboard.writeText(code.textContent.trim());
        if (status) status.textContent = 'Command copied.';
      } catch {
        if (status) status.textContent = 'Select and copy the command above.';
      }
    });
  }
});

const layers = document.querySelector('.layers');
if (layers) {
  const caption = layers.nextElementSibling;
  const deploymentText = caption.textContent;
  const choices = layers.querySelectorAll('button');
  layers.hidden = false;
  choices.forEach((choice, index) => {
    choice.addEventListener('click', () => {
      choices.forEach(button => button.setAttribute('aria-pressed', String(button === choice)));
      document.querySelector('.map').classList.toggle('collect', index === 1);
      caption.textContent = index === 1
        ? 'Calibrate storage thresholds so auto-upgrades trigger from Recommended Upgrades (Heroes skipped by default).'
        : deploymentText;
    });
  });
}
