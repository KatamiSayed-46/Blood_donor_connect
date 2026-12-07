const SERVICE_URL = () => (process.env.CRYSTAL_REPORT_SERVICE_URL || '').replace(/\/$/, '');

async function renderPdf({ reportKey, filters }) {
  const base = SERVICE_URL();
  if (!base) {
    const error = new Error('Crystal Reports service is not configured');
    error.code = 'CRYSTAL_NOT_CONFIGURED';
    error.status = 503;
    throw error;
  }
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), Number(process.env.CRYSTAL_REPORT_TIMEOUT_MS || 30000));
  try {
    const headers = { 'content-type': 'application/json', accept: 'application/pdf' };
    if (process.env.CRYSTAL_REPORT_SERVICE_TOKEN) {
      headers.authorization = `Bearer ${process.env.CRYSTAL_REPORT_SERVICE_TOKEN}`;
    }
    const response = await fetch(`${base}/render`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ reportKey, filters }),
      signal: controller.signal,
    });
    if (!response.ok) {
      const error = new Error(`Crystal Reports service returned HTTP ${response.status}`);
      error.code = 'CRYSTAL_SERVICE_ERROR';
      error.status = 502;
      throw error;
    }
    return Buffer.from(await response.arrayBuffer());
  } catch (error) {
    if (error.name === 'AbortError') {
      error.code = 'CRYSTAL_SERVICE_TIMEOUT';
      error.status = 504;
    }
    throw error;
  } finally {
    clearTimeout(timeout);
  }
}

module.exports = { renderPdf };
