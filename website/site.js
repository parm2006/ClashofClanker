const command = document.querySelector('#setup-command');
const copyButton = document.querySelector('.copy');
const copyStatus = document.querySelector('.copy-status');

if (command && copyButton && copyStatus && navigator.clipboard?.writeText) {
  copyButton.hidden = false;

  copyButton.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(command.textContent);
      copyStatus.textContent = 'Command copied.';
    } catch {
      copyStatus.textContent = 'Select and copy the command above.';
    }
  });
}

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
