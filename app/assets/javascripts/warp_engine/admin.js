(function() {
  const PATH_INPUT_SELECTOR = 'input[id*="release_assets_attributes"][id$="_path"]:not([data-browse-added])';
  const TEXTS = {
    en: {
      browse: 'Browse',
      dropHint: 'or drag & drop files here',
      error: 'Error: ',
      loading: 'Loading...',
      name: 'Name',
      newFolder: 'The release folder does not exist yet; the first upload creates it.',
      pickFirst: 'Select a file first',
      pickerTitle: 'Select file or folder',
      select: 'Select',
      size: 'Size',
      type: 'Type',
      unknownError: 'unknown error',
      upload: 'Upload',
      uploadError: 'Upload error: ',
      uploadFailed: 'Upload failed: ',
      uploading: 'Uploading '
    },
    hu: {
      browse: 'Tallózás',
      dropHint: 'vagy húzza ide a fájlokat',
      error: 'Hiba: ',
      loading: 'Betöltés...',
      name: 'Név',
      newFolder: 'A Release mappája még nem létezik; az első feltöltés létrehozza.',
      pickFirst: 'Előbb válasszon fájlt',
      pickerTitle: 'Fájl vagy mappa kiválasztása',
      select: 'Kiválasztás',
      size: 'Méret',
      type: 'Típus',
      unknownError: 'ismeretlen hiba',
      upload: 'Feltöltés',
      uploadError: 'Feltöltési hiba: ',
      uploadFailed: 'A feltöltés nem sikerült: ',
      uploading: 'Feltöltés: '
    }
  };
  const texts = TEXTS[document.documentElement.lang] || TEXTS.en;
  let pickerTarget = null;
  let releaseFolder = '';

  function build(tag, attributes, ...children) {
    const element = document.createElement(tag);
    Object.entries(attributes).forEach(function([name, value]) { element.setAttribute(name, value); });
    element.append(...children);
    return element;
  }

  function releaseFolderFor(input) {
    const nameInput = document.getElementById('software_name');
    const versionInput = document.getElementById(input.id.replace(/_release_assets_attributes_.*$/, '_version'));
    const name = nameInput ? nameInput.value.trim() : '';
    const version = versionInput ? versionInput.value.trim() : '';
    return name && version ? name + '/' + version : '';
  }

  function addBrowseButtons() {
    document.querySelectorAll(PATH_INPUT_SELECTOR).forEach(function(input) {
      input.setAttribute('data-browse-added', 'true');
      const button = build('a', { href: '#', class: 'fm-browse-btn' }, texts.browse);
      button.addEventListener('click', function(event) {
        event.preventDefault();
        pickerTarget = input;
        releaseFolder = releaseFolderFor(input);
        openPicker(releaseFolder);
      });
      input.parentNode.insertBefore(button, input.nextSibling);
    });
  }

  function openPicker(folder) {
    closePicker();
    const closeButton = build('button', { class: 'fm-modal-close' }, '×');
    closeButton.addEventListener('click', closePicker);
    const body = build('div', { class: 'fm-modal-body', id: 'fm-picker-body' }, loadingNote(texts.loading));
    body.addEventListener('click', handlePickerClick);

    const overlay = build('div', { class: 'fm-modal-overlay', id: 'fm-picker-overlay' },
      build('div', { class: 'fm-modal' },
        build('div', { class: 'fm-modal-header' },
          build('span', { class: 'fm-modal-title' }, texts.pickerTitle),
          closeButton),
        body));
    overlay.addEventListener('click', function(event) {
      if (event.target === overlay) closePicker();
    });

    document.body.appendChild(overlay);
    document.body.style.overflow = 'hidden';

    loadFolder(folder);
  }

  function closePicker() {
    const overlay = document.getElementById('fm-picker-overlay');
    if (overlay) overlay.remove();
    document.body.style.overflow = '';
  }

  function selectPath(absolutePath) {
    if (pickerTarget) {
      pickerTarget.value = absolutePath;
      pickerTarget.dispatchEvent(new Event('change', { bubbles: true }));
    }
    closePicker();
  }

  function loadingNote(text) {
    return build('div', { class: 'fm-modal-loading' }, text);
  }

  function loadFolder(folder) {
    const body = document.getElementById('fm-picker-body');
    if (!body) return;
    body.replaceChildren(loadingNote(texts.loading));

    fetch('/admin/files/list?dir=' + encodeURIComponent(folder))
      .then(function(response) { return response.json(); })
      .then(function(listing) {
        renderFolder(listing.entries || [], listing.dir || '', listing.root || '', listing.rootName || 'files', !!listing.error);
      })
      .catch(function(error) {
        body.replaceChildren(build('div', { class: 'fm-modal-error' }, texts.error + error.message));
      });
  }

  function folderLink(folder, text) {
    return build('a', { href: '#', 'data-dir': folder }, text);
  }

  function breadcrumbs(folder, rootName) {
    const trail = build('div', { class: 'fm-breadcrumbs' }, folderLink('', rootName + '/'));
    let path = '';
    folder.split('/').filter(Boolean).forEach(function(part) {
      path = path ? path + '/' + part : part;
      trail.append(folderLink(path, part + '/'));
    });
    return trail;
  }

  function uploadArea(folder) {
    const area = build('div', { class: 'fm-actions fm-dropzone', id: 'fm-picker-dropzone' },
      build('input', { type: 'file', id: 'fm-picker-file' }),
      build('button', { class: 'fm-btn', id: 'fm-picker-upload-btn' }, texts.upload),
      build('span', { class: 'fm-drop-hint' }, texts.dropHint));
    acceptDrops(area, function(file) { uploadToPicker(file, folder); });
    return area;
  }

  function parentRow(folder) {
    const parent = folder.includes('/') ? folder.substring(0, folder.lastIndexOf('/')) : '';
    return build('tr', {},
      build('td', { class: 'fm-type' }, 'DIR'),
      build('td', {}, folderLink(parent, '..')),
      build('td', {}),
      build('td', {}));
  }

  function entryRow(entry, root) {
    const folder = entry.type === 'directory';
    const absolutePath = root.replace(/\/$/, '') + '/' + entry.path;
    return build('tr', {},
      build('td', { class: 'fm-type' }, folder ? 'DIR' : 'FILE'),
      build('td', {}, folder ? folderLink(entry.path, entry.name) : entry.name),
      build('td', {}, entry.size ? humanSize(entry.size) : ''),
      build('td', {}, build('a', { href: '#', class: 'fm-btn fm-btn-select', 'data-select': absolutePath }, texts.select)));
  }

  function renderFolder(entries, folder, root, rootName, missing) {
    const body = document.getElementById('fm-picker-body');
    if (!body) return;

    const rows = entries.map(function(entry) { return entryRow(entry, root); });
    if (folder) rows.unshift(parentRow(folder));

    body.replaceChildren(breadcrumbs(folder, rootName));
    if (missing && folder && folder === releaseFolder) {
      body.append(loadingNote(texts.newFolder));
    }
    body.append(
      uploadArea(folder),
      build('table', { class: 'fm-table' },
        build('thead', {},
          build('tr', {},
            build('th', { class: 'fm-col-type' }, texts.type),
            build('th', {}, texts.name),
            build('th', { class: 'fm-col-size' }, texts.size),
            build('th', { class: 'fm-col-select' }))),
        build('tbody', {}, ...rows)));
  }

  function acceptDrops(dropzone, onFile) {
    ['dragenter', 'dragover'].forEach(function(eventName) {
      dropzone.addEventListener(eventName, function(event) { event.preventDefault(); dropzone.classList.add('fm-dragover'); });
    });
    ['dragleave', 'drop'].forEach(function(eventName) {
      dropzone.addEventListener(eventName, function(event) { event.preventDefault(); dropzone.classList.remove('fm-dragover'); });
    });
    dropzone.addEventListener('drop', function(event) {
      const files = event.dataTransfer.files;
      if (files.length) onFile(files[0]);
    });
  }

  function handlePickerClick(event) {
    const target = event.target;

    if (target.tagName === 'A' && target.hasAttribute('data-dir')) {
      event.preventDefault();
      loadFolder(target.getAttribute('data-dir'));
      return;
    }

    if (target.hasAttribute('data-select')) {
      event.preventDefault();
      selectPath(target.getAttribute('data-select'));
      return;
    }

    if (target.id === 'fm-picker-upload-btn') {
      event.preventDefault();
      const fileInput = document.getElementById('fm-picker-file');
      if (!fileInput || !fileInput.files.length) { alert(texts.pickFirst); return; }
      uploadToPicker(fileInput.files[0], currentPickerFolder());
    }
  }

  function currentPickerFolder() {
    const links = document.querySelectorAll('#fm-picker-body .fm-breadcrumbs a');
    return links.length ? links[links.length - 1].getAttribute('data-dir') || '' : '';
  }

  function sendFile(file, folder, create) {
    const csrfToken = document.querySelector('meta[name="csrf-token"]');
    const form = new FormData();
    form.append('file', file);
    form.append('dir', folder);
    if (create) form.append('create', '1');

    return fetch('/admin/files/ajax_upload', {
      method: 'POST',
      headers: csrfToken ? { 'X-CSRF-Token': csrfToken.getAttribute('content') } : {},
      body: form
    }).then(function(response) { return response.json(); });
  }

  function uploadToPicker(file, folder) {
    const hint = document.querySelector('.fm-drop-hint');
    if (hint) hint.textContent = texts.uploading + file.name + '...';

    sendFile(file, folder, !!folder && folder === releaseFolder)
      .then(function(answer) {
        if (answer.ok) {
          loadFolder(folder);
        } else {
          alert(texts.uploadFailed + (answer.error || texts.unknownError));
          if (hint) hint.textContent = texts.dropHint;
        }
      })
      .catch(function(error) {
        alert(texts.uploadError + error.message);
        if (hint) hint.textContent = texts.dropHint;
      });
  }

  function humanSize(bytes) {
    if (bytes < 1024) return bytes + ' B';
    if (bytes < 1048576) return (bytes / 1024).toFixed(1) + ' KB';
    return (bytes / 1048576).toFixed(1) + ' MB';
  }

  function initPageDropzone() {
    const dropzone = document.getElementById('fm-page-dropzone');
    if (!dropzone) return;

    acceptDrops(dropzone, function(file) {
      const folderInput = dropzone.querySelector('input[name="dir"]');
      sendFile(file, folderInput ? folderInput.value : '', false)
        .then(function(answer) {
          if (answer.ok) window.location.reload();
          else alert(texts.uploadFailed + (answer.error || texts.unknownError));
        })
        .catch(function(error) { alert(texts.uploadError + error.message); });
    });
  }

  document.addEventListener('DOMContentLoaded', function() {
    addBrowseButtons();
    initPageDropzone();
  });

  if (typeof jQuery !== 'undefined') {
    jQuery(document).on('has_many_add:after', function() {
      setTimeout(addBrowseButtons, 50);
    });
  }
})();

(function() {
  function showTransport(select) {
    const chosen = select.value;
    document.querySelectorAll('[data-we-transport]').forEach(function(fieldset) {
      const on = fieldset.getAttribute('data-we-transport') === chosen;
      fieldset.style.display = on ? '' : 'none';
      fieldset.querySelectorAll('input, select, textarea').forEach(function(input) { input.disabled = !on; });
    });
  }

  document.addEventListener('change', function(event) {
    if (event.target.matches && event.target.matches('[data-we-transport-select]')) showTransport(event.target);
  });
})();
