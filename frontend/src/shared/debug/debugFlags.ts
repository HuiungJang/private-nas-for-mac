export const isDebugUploadEnabled = (): boolean => {
  if (typeof window === 'undefined') return false;

  try {
    const params = new URLSearchParams(window.location.search);
    if (params.get('debugUpload') === '1') return true;

    // allow both "1" and "true" to be forgiving
    const v = window.localStorage.getItem('NAS_DEBUG_UPLOAD');
    return v === '1' || v?.toLowerCase() === 'true';
  } catch {
    return false;
  }
};

export const debugUploadLog = (...args: unknown[]) => {
  if (!isDebugUploadEnabled()) return;
  // eslint-disable-next-line no-console
  console.log('[debugUpload]', ...args);
};
