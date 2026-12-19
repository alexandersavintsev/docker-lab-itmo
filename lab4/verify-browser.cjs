const { readFile } = require('node:fs/promises');
const path = require('node:path');
const { chromium } = require(path.join(process.env.RUNNER_TEMP, 'lab4-browser/node_modules/playwright'));

async function verifyBrowser() {
  const browser = await chromium.launch();
  try {
    const page = await browser.newPage({ viewport: { width: 1360, height: 900 } });
    await page.goto('http://127.0.0.1:8000/hub/login');
    await page.locator('input[name="username"]').fill('student');
    await page.locator('input[name="password"]').fill(process.env.LAB4_PASSWORD);
    await page.locator('input[type="submit"], button[type="submit"]').click();
    await page.waitForURL('**/user/student/lab**', { timeout: 90_000 });
    await page.locator('.jp-Launcher').waitFor({ timeout: 60_000 });
    await page.screenshot({ path: 'lab4/screenshots/jupyterlab.png' });
    console.log('Вход пользователя student и запуск JupyterLab подтверждены.');

    const report = await browser.newPage({ viewport: { width: 1360, height: 900 } });
    await report.setContent(`
      <!DOCTYPE html><html lang="ru"><meta charset="utf-8">
      <title>ЛР 4 · вывод kubectl</title>
      <style>
        body { margin: 28px; color: #e6edf3; background: #0d1117; }
        h1 { font: 600 23px system-ui, sans-serif; }
        pre { font: 15px/1.5 monospace; }
      </style>
      <h1>ЛР 4 · вывод kubectl в GitHub Actions</h1><pre></pre></html>
    `);
    const output = await readFile(path.join(process.env.RUNNER_TEMP, 'lab4-kubectl.txt'), 'utf8');
    await report.locator('pre').evaluate((element, text) => { element.textContent = text; }, output);
    await report.screenshot({ path: 'lab4/screenshots/kubernetes.png', fullPage: true });
  } finally {
    await browser.close();
  }
}

verifyBrowser().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
