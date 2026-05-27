const app = document.getElementById('app');
const plateText = document.getElementById('plateText');
const sideText = document.getElementById('sideText');
const progressText = document.getElementById('progressText');
const completeBtn = document.getElementById('completeBtn');
const cancelBtn = document.getElementById('cancelBtn');
const closeBtn = document.getElementById('closeBtn');
const canvasWrap = document.getElementById('canvasWrap');
const fingerprintCanvas = document.getElementById('fingerprintCanvas');
const powderCanvas = document.getElementById('powderCanvas');
const fpCtx = fingerprintCanvas.getContext('2d');
const powderCtx = powderCanvas.getContext('2d');

const resourceName = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'az_fingerprint_evidence';
const UI = window.FP_UI_CONFIG || {};

let isOpen = false;
let isDrawing = false;
let revealThreshold = 42;
let revealPercent = 0;
let lastProgressCheck = 0;
let seedValue = 'seed';

const fingerprintImage = new Image();
fingerprintImage.src = UI.fingerprintImage || 'fingerprint_realistic.png?v=5';

function hashSeed(seed) {
    let h = 2166136261;
    for (let i = 0; i < seed.length; i += 1) {
        h ^= seed.charCodeAt(i);
        h = Math.imul(h, 16777619);
    }
    return h >>> 0;
}

function createRng(seed) {
    let state = hashSeed(seed) || 1;
    return () => {
        state ^= state << 13;
        state ^= state >>> 17;
        state ^= state << 5;
        return ((state >>> 0) % 10000) / 10000;
    };
}

function clearCanvases() {
    fpCtx.clearRect(0, 0, fingerprintCanvas.width, fingerprintCanvas.height);
    powderCtx.clearRect(0, 0, powderCanvas.width, powderCanvas.height);
}

function drawFingerprint(seed) {
    const w = fingerprintCanvas.width;
    const h = fingerprintCanvas.height;
    const rng = createRng(seed);

    fpCtx.clearRect(0, 0, w, h);

    const bg = fpCtx.createRadialGradient(w * 0.5, h * 0.42, 30, w * 0.5, h * 0.5, w * 0.62);
    bg.addColorStop(0, '#0d1320');
    bg.addColorStop(1, '#070b12');
    fpCtx.fillStyle = bg;
    fpCtx.fillRect(0, 0, w, h);

    fpCtx.save();
    fpCtx.translate(w / 2, h / 2);

    const rotationMin = Number.isFinite(UI.fingerprintRotationMin) ? UI.fingerprintRotationMin : -0.15;
    const rotationMax = Number.isFinite(UI.fingerprintRotationMax) ? UI.fingerprintRotationMax : 0.08;
    const scaleMin = Number.isFinite(UI.fingerprintScaleMin) ? UI.fingerprintScaleMin : 0.88;
    const scaleMax = Number.isFinite(UI.fingerprintScaleMax) ? UI.fingerprintScaleMax : 0.96;
    const rotation = rotationMin + (rng() * (rotationMax - rotationMin));
    const scale = scaleMin + (rng() * (scaleMax - scaleMin));
    fpCtx.rotate(rotation);
    fpCtx.scale(scale, scale);

    if (fingerprintImage.complete && fingerprintImage.naturalWidth > 0) {
        const targetH = h * (Number.isFinite(UI.fingerprintScale) ? UI.fingerprintScale : 0.72);
        const targetW = targetH * (fingerprintImage.naturalWidth / fingerprintImage.naturalHeight);
        const x = -targetW / 2;
        const y = -targetH / 2;

        fpCtx.globalAlpha = Number.isFinite(UI.fingerprintShadowAlpha) ? UI.fingerprintShadowAlpha : 0.18;
        fpCtx.filter = `blur(${Number.isFinite(UI.fingerprintShadowBlur) ? UI.fingerprintShadowBlur : 8}px)`;
        fpCtx.drawImage(fingerprintImage, x + 4, y + 8, targetW, targetH);

        fpCtx.globalAlpha = Number.isFinite(UI.fingerprintMainAlpha) ? UI.fingerprintMainAlpha : 0.92;
        fpCtx.filter = 'none';
        fpCtx.drawImage(fingerprintImage, x, y, targetW, targetH);

        fpCtx.globalAlpha = 0.08;
        fpCtx.strokeStyle = '#8fb3ff';
        fpCtx.lineWidth = 2;
        fpCtx.beginPath();
        fpCtx.ellipse(0, 0, targetW * 0.54, targetH * 0.56, 0, 0, Math.PI * 2);
        fpCtx.stroke();
    } else {
        fpCtx.globalAlpha = 0.9;
        fpCtx.fillStyle = UI.fingerprintTint || '#dfe9ff';
        fpCtx.font = 'bold 28px sans-serif';
        fpCtx.textAlign = 'center';
        fpCtx.fillText('Fingerprint asset missing', 0, 0);
    }

    fpCtx.restore();
}

fingerprintImage.onload = () => {
    if (isOpen) drawFingerprint(seedValue);
};

function drawPowder() {
    const w = powderCanvas.width;
    const h = powderCanvas.height;
    powderCtx.clearRect(0, 0, w, h);

    const gradient = powderCtx.createLinearGradient(0, 0, w, h);
    gradient.addColorStop(0, UI.powderStartColor || 'rgba(224, 228, 234, 0.96)');
    gradient.addColorStop(1, UI.powderEndColor || 'rgba(190, 196, 204, 0.98)');
    powderCtx.fillStyle = gradient;
    powderCtx.fillRect(0, 0, w, h);

    const speckCount = Number.isFinite(UI.powderSpeckCount) ? UI.powderSpeckCount : 5200;
    const speckSizeMin = Number.isFinite(UI.powderSpeckSizeMin) ? UI.powderSpeckSizeMin : 0.25;
    const speckSizeMax = Number.isFinite(UI.powderSpeckSizeMax) ? UI.powderSpeckSizeMax : 2.05;
    const speckAlphaMin = Number.isFinite(UI.powderSpeckAlphaMin) ? UI.powderSpeckAlphaMin : 0.015;
    const speckAlphaMax = Number.isFinite(UI.powderSpeckAlphaMax) ? UI.powderSpeckAlphaMax : 0.08;
    const speckRgb = UI.powderSpeckColor || '255,255,255';

    for (let i = 0; i < speckCount; i += 1) {
        const x = Math.random() * w;
        const y = Math.random() * h;
        const size = Math.random() * (speckSizeMax - speckSizeMin) + speckSizeMin;
        const alpha = Math.random() * (speckAlphaMax - speckAlphaMin) + speckAlphaMin;
        powderCtx.fillStyle = `rgba(${speckRgb},${alpha})`;
        powderCtx.beginPath();
        powderCtx.arc(x, y, size, 0, Math.PI * 2);
        powderCtx.fill();
    }
}

function eraseAt(clientX, clientY) {
    const rect = canvasWrap.getBoundingClientRect();
    const x = ((clientX - rect.left) / rect.width) * powderCanvas.width;
    const y = ((clientY - rect.top) / rect.height) * powderCanvas.height;

    powderCtx.save();
    powderCtx.globalCompositeOperation = 'destination-out';
    const brushRadius = Number.isFinite(UI.brushRadius) ? UI.brushRadius : 24;
    const innerRadius = Number.isFinite(UI.brushInnerRadius) ? UI.brushInnerRadius : 3;
    const hardness = Number.isFinite(UI.brushHardness) ? UI.brushHardness : 0.72;
    const brush = powderCtx.createRadialGradient(x, y, innerRadius, x, y, brushRadius);
    brush.addColorStop(0, 'rgba(0,0,0,0.98)');
    brush.addColorStop(hardness, 'rgba(0,0,0,0.68)');
    brush.addColorStop(1, 'rgba(0,0,0,0.0)');
    powderCtx.fillStyle = brush;
    powderCtx.beginPath();
    powderCtx.arc(x, y, brushRadius, 0, Math.PI * 2);
    powderCtx.fill();
    powderCtx.restore();

    const now = performance.now();
    const progressCheckMs = Number.isFinite(UI.progressCheckMs) ? UI.progressCheckMs : 120;
    if (now - lastProgressCheck > progressCheckMs) {
        lastProgressCheck = now;
        updateRevealProgress();
    }
}

function updateRevealProgress() {
    const { width, height } = powderCanvas;
    const imageData = powderCtx.getImageData(0, 0, width, height).data;
    let transparent = 0;
    const total = width * height;
    const alphaCutoff = Number.isFinite(UI.progressAlphaCutoff) ? UI.progressAlphaCutoff : 20;
    for (let i = 3; i < imageData.length; i += 4) {
        if (imageData[i] < alphaCutoff) transparent += 1;
    }

    revealPercent = Math.round((transparent / total) * 100);
    progressText.textContent = `Reveal: ${revealPercent}%`;
    completeBtn.disabled = revealPercent < revealThreshold;
}

function resetUi(data) {
    seedValue = data.seed || `${Date.now()}`;
    revealThreshold = Number(data.threshold) || 42;
    revealPercent = 0;
    progressText.textContent = 'Reveal: 0%';
    plateText.textContent = `Plate: ${data.plate || 'UNKNOWN'}`;
    sideText.textContent = `Side: ${(data.side || 'unknown').toUpperCase()}`;
    completeBtn.disabled = true;
    clearCanvases();
    drawFingerprint(seedValue);
    drawPowder();
}

function openUi(data) {
    isOpen = true;
    app.classList.remove('hidden');
    resetUi(data);
}

function closeUi() {
    isOpen = false;
    isDrawing = false;
    app.classList.add('hidden');
}

async function postNui(name, data = {}) {
    await fetch(`https://${resourceName}/${name}`, {
        method: 'POST',
        headers: {
            'Content-Type': 'application/json; charset=UTF-8'
        },
        body: JSON.stringify(data)
    });
}

window.addEventListener('message', (event) => {
    const data = event.data || {};
    if (data.action === 'open') openUi(data);
    if (data.action === 'close') closeUi();
});

canvasWrap.addEventListener('mousedown', (event) => {
    if (!isOpen) return;
    isDrawing = true;
    eraseAt(event.clientX, event.clientY);
});

window.addEventListener('mouseup', () => {
    isDrawing = false;
});

window.addEventListener('mousemove', (event) => {
    if (!isOpen || !isDrawing) return;
    eraseAt(event.clientX, event.clientY);
});

canvasWrap.addEventListener('touchstart', (event) => {
    if (!isOpen) return;
    isDrawing = true;
    const touch = event.touches[0];
    eraseAt(touch.clientX, touch.clientY);
    event.preventDefault();
}, { passive: false });

window.addEventListener('touchend', () => {
    isDrawing = false;
}, { passive: true });

window.addEventListener('touchmove', (event) => {
    if (!isOpen || !isDrawing) return;
    const touch = event.touches[0];
    if (!touch) return;
    eraseAt(touch.clientX, touch.clientY);
    event.preventDefault();
}, { passive: false });

completeBtn.addEventListener('click', () => {
    if (completeBtn.disabled) return;
    postNui('dustComplete', { revealPercent });
});

cancelBtn.addEventListener('click', () => postNui('close'));
closeBtn.addEventListener('click', () => postNui('close'));

window.addEventListener('keydown', (event) => {
    if (!isOpen) return;
    if (event.key === 'Escape') postNui('close');
});


function applyUiConfig() {
    const root = document.documentElement;
    root.style.setProperty('--text', UI.panelTextColor || '#e7edf8');
    root.style.setProperty('--muted', UI.mutedTextColor || '#9cabbe');
    root.style.setProperty('--primary', UI.primaryButtonColor || '#7aa2f7');
    root.style.setProperty('--panel-bg', UI.panelBackgroundColor || 'rgba(9, 17, 32, 0.92)');
    root.style.setProperty('--panel-border', UI.panelBorderColor || 'rgba(114, 143, 196, 0.22)');
    root.style.setProperty('--panel-shadow', UI.panelShadow || '0 26px 80px rgba(0, 0, 0, 0.42)');
    root.style.setProperty('--panel-backdrop', UI.panelBackdropFilter || 'blur(14px)');
    root.style.setProperty('--meta-bg', UI.metaChipBackgroundColor || 'rgba(255, 255, 255, 0.06)');
    root.style.setProperty('--meta-border', UI.metaChipBorderColor || 'rgba(255, 255, 255, 0.05)');
    root.style.setProperty('--canvas-bg', UI.canvasBackgroundColor || 'rgba(220, 225, 232, 0.96)');
    root.style.setProperty('--canvas-border', UI.canvasBorderColor || 'rgba(255, 255, 255, 0.08)');

    const primaryButtons = document.querySelectorAll('.primary');
    primaryButtons.forEach((btn) => {
        btn.style.background = UI.primaryButtonColor || '#7aa2f7';
        btn.style.color = UI.primaryButtonTextColor || '#0b1020';
    });

    document.querySelectorAll('.secondary').forEach((btn) => {
        btn.style.background = UI.secondaryButtonColor || 'rgba(255, 255, 255, 0.08)';
        btn.style.color = UI.secondaryButtonTextColor || '#e7edf8';
    });

    document.querySelectorAll('.ghost').forEach((btn) => {
        btn.style.background = UI.closeButtonColor || 'rgba(255, 255, 255, 0.08)';
        btn.style.color = UI.closeButtonTextColor || '#e7edf8';
    });

    const scanner = document.querySelector('.scanner');
    if (scanner) {
        scanner.style.display = UI.scannerEnabled === false ? 'none' : 'block';
        scanner.style.background = `linear-gradient(180deg, transparent 0%, ${UI.scannerColor || 'rgba(122, 162, 247, 0.08)'} 48%, transparent 100%)`;
    }
}

applyUiConfig();
