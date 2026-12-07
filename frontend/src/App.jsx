import { useEffect, useRef, useState } from 'react'
import './App.css'
import heroImage from '../pulmopredict-hero.png'

// Unchanged backend contract: POST multipart "file" -> { disease, confidence,
// classScores, enhancedImage, affectedImage, localizationNote, message }
const API_URL = 'http://localhost:8080/api/xray/upload'
const MAX_MB = 10

const CLASSES = [
  { key: 'NORMAL', label: 'Normal', definition: 'No obvious abnormality: clear lungs with sharp outlines.' },
  { key: 'PNEUMONIA', label: 'Pneumonia', definition: 'Lung infection that inflames the air sacs, often with fluid or pus.' },
  { key: 'Tuberculosis', label: 'Tuberculosis', definition: 'Bacterial lung infection that can scar or form cavities in the lungs.' },
  { key: 'PleuralEffusion', label: 'Pleural Effusion', definition: 'Fluid build-up between the lung and the chest wall.' },
]

const norm = (s) => String(s ?? '').toLowerCase().replace(/[^a-z]/g, '')
const clamp = (v, lo = 0, hi = 100) => Math.max(lo, Math.min(hi, v))
const toPct = (v) => {
  const n = Number(v)
  return v != null && Number.isFinite(n) ? clamp(n * 100) : null
}
const fmt = (v) => {
  const p = toPct(v)
  return p === null ? '—' : `${p.toFixed(2)}%`
}

const COMMON_LIMITS =
  'This result is a model score for the whole image. It cannot confirm a disease, identify the cause, or measure severity, and it can be wrong. Only a qualified clinician, using your symptoms, examination and tests, can diagnose. Seek urgent medical care for severe breathlessness, chest pain, coughing up blood or confusion.'

const DISEASE_INFO = {
  normal: {
    name: 'Normal Chest X-ray',
    overview:
      'A normal chest X-ray shows clear lung fields, sharp outlines of the ribs and diaphragm, and a heart and central chest of normal size. A leading "Normal" score means the model judged this image closest to the normal examples it learned from. It does not prove the lungs are healthy.',
    xray: [
      'Evenly dark, clear lung fields without patchy or dense areas',
      'Sharp, smoothly curved diaphragm and clear lower lung corners',
      'Heart and central structures of normal size and position',
    ],
    symptoms: [
      'A normal X-ray does not rule out illness',
      'Early or mild infection, small nodules and some lung conditions can be invisible on a single X-ray',
      'Persistent cough, fever, breathlessness or weight loss still deserve medical review',
    ],
    followUp: [
      'If you have symptoms, see a doctor even when the X-ray looks normal',
      'A clinician may suggest repeat imaging, a CT scan or lab tests depending on your symptoms',
    ],
  },
  pneumonia: {
    name: 'Pneumonia',
    overview:
      'Pneumonia is an infection that inflames the air sacs (alveoli) in one or both lungs, which can fill with fluid or pus. Bacteria, viruses or fungi can cause it. It ranges from mild to life-threatening, especially in young children, older adults and people with weakened immunity.',
    xray: [
      'Patchy or solid white areas (consolidation) in part of a lung',
      'A single lobe may be affected; viral types often show hazy patterns in both lungs',
      'Air bronchograms: dark airways visible inside the white area',
      'A small pleural effusion (fluid around the lung) may accompany it',
    ],
    symptoms: [
      'Cough, with or without phlegm',
      'Fever, chills and sweating',
      'Shortness of breath or fast breathing',
      'Chest pain when breathing or coughing',
      'Tiredness and loss of appetite',
    ],
    followUp: [
      'Physical examination, oxygen level check and often blood tests',
      'Sputum or other tests to identify the cause',
      'Bacterial pneumonia is usually treated with antibiotics; viral and fungal types need different treatment',
      'Rest, fluids and a follow-up review if symptoms persist',
    ],
  },
  tuberculosis: {
    name: 'Tuberculosis (TB)',
    overview:
      'Tuberculosis is a bacterial infection caused by Mycobacterium tuberculosis. It mainly affects the lungs and spreads through the air when a person with active lung TB coughs. It is curable with a full course of treatment, but can be serious if untreated.',
    xray: [
      'Patchy opacities, often in the upper parts of the lungs',
      'Cavities (hollow areas) inside lung tissue',
      'Small nodules, scarring or enlarged lymph nodes near the heart',
      'In some cases fluid around the lung, or many tiny spots through both lungs (miliary pattern)',
    ],
    symptoms: [
      'Cough lasting more than 2 to 3 weeks, sometimes with blood',
      'Fever and night sweats',
      'Unintended weight loss and tiredness',
      'Chest pain and breathlessness',
    ],
    followUp: [
      'An X-ray alone cannot confirm TB; confirmation needs lab tests such as a sputum smear, culture or molecular test (for example Xpert)',
      'Active TB is treated with a combination of antibiotics for several months under medical supervision',
      'See a doctor or TB clinic promptly and follow their advice about close contact with others',
    ],
  },
  pleuraleffusion: {
    name: 'Pleural Effusion',
    overview:
      'Pleural effusion is an abnormal build-up of fluid in the pleural space, the thin gap between the lung and the chest wall. It is a sign of another condition rather than a disease on its own. Common causes include heart failure, infections such as pneumonia or TB, cancer, and liver or kidney disease.',
    xray: [
      'Blunting or loss of the sharp angle at the lower edge of the lung',
      'A white area at the lung base with a curved upper edge (meniscus sign)',
      'The lower part of one lung looking hazy or hidden',
      'A large effusion can push the heart and windpipe to the opposite side',
    ],
    symptoms: [
      'Shortness of breath, especially when lying flat',
      'Sharp chest pain that worsens with deep breaths',
      'Dry cough',
      'Small effusions may cause no symptoms',
    ],
    followUp: [
      'Ultrasound or CT scan to confirm and measure the fluid',
      'Sampling the fluid (thoracentesis) to find the cause',
      'Treatment focuses on the underlying cause; large effusions may be drained',
    ],
  },
}

function FactBox({ title, items, wide }) {
  return (
    <div className={`fact${wide ? ' wide' : ''}`}>
      <h4>{title}</h4>
      <ul>{items.map((item) => <li key={item}>{item}</li>)}</ul>
    </div>
  )
}

function Interpretation({ disease }) {
  const info = DISEASE_INFO[norm(disease)]
  return (
    <section className="card interpretation" aria-labelledby="interp-h">
      <h2 id="interp-h">Interpretation</h2>
      <p>
        The model assigned its highest score to <b>{disease}</b>. This is an
        image-level classification, not a confirmed finding. Scores are not
        calibrated probabilities, and the classifier does not explain which image
        features drove the result.
      </p>
      {info && (
        <>
          <h3>About {info.name}</h3>
          <p>{info.overview}</p>
          <div className="facts">
            <FactBox title="Typical Chest X-ray Findings" items={info.xray} />
            <FactBox title="Symptoms To Watch For" items={info.symptoms} />
          </div>
          <FactBox wide title="Usual Medical Follow-up" items={info.followUp} />
        </>
      )}
      <div className="warn">
        <h4>What This Result Cannot Tell You</h4>
        <p>{COMMON_LIMITS}</p>
      </div>
    </section>
  )
}

/* Drag-to-compare slider: original on the left, enhanced on the right. */
function CompareSlider({ original, enhanced }) {
  const [pos, setPos] = useState(50)
  const [touched, setTouched] = useState(false)
  const boxRef = useRef(null)
  const dragging = useRef(false)

  function moveTo(clientX) {
    const rect = boxRef.current.getBoundingClientRect()
    setPos(clamp(((clientX - rect.left) / rect.width) * 100))
  }
  function onPointerDown(e) {
    dragging.current = true
    e.currentTarget.setPointerCapture(e.pointerId)
    setTouched(true)
    moveTo(e.clientX)
  }
  function onPointerMove(e) {
    if (dragging.current) moveTo(e.clientX)
  }
  function stop() {
    dragging.current = false
  }
  function onKeyDown(e) {
    const step = e.shiftKey ? 10 : 2
    const keys = {
      ArrowLeft: pos - step,
      ArrowRight: pos + step,
      Home: 0,
      End: 100,
    }
    if (e.key in keys) {
      e.preventDefault()
      setTouched(true)
      setPos(clamp(keys[e.key]))
    }
  }

  return (
    <div
      className="comparison-slider"
      ref={boxRef}
      onPointerDown={onPointerDown}
      onPointerMove={onPointerMove}
      onPointerUp={stop}
      onPointerCancel={stop}
    >
      <img
        src={original}
        alt="Original chest X-ray"
        className="comparison-image"
        draggable="false"
      />

      <div
        className="comparison-after-clip"
        style={{ clipPath: `inset(0 0 0 ${pos}%)` }}
      >
        <img
          src={enhanced}
          alt="Enhanced chest X-ray"
          className="comparison-image"
          draggable="false"
        />
      </div>

      <span className="comparison-tag comparison-tag-original">Original</span>
      <span className="comparison-tag comparison-tag-enhanced">Enhanced</span>

      <div className="comparison-divider" style={{ left: `${pos}%` }}>
        <button
          type="button"
          className="comparison-handle"
          role="slider"
          aria-label="Compare original and enhanced image"
          aria-valuemin={0}
          aria-valuemax={100}
          aria-valuenow={Math.round(pos)}
          onKeyDown={onKeyDown}
        >
          ‹ ›
        </button>
      </div>
      <span className={`comparison-hint${touched ? ' comparison-hint-hidden' : ''}`}>
        drag to compare
      </span>
    </div>
  )
}

function ThemeToggle({ theme, onToggle }) {
  const dark = theme === 'dark'
  return (
    <button
      className="theme-toggle"
      onClick={onToggle}
      aria-label={`Switch to ${dark ? 'light' : 'dark'} mode`}
      title={`Switch to ${dark ? 'light' : 'dark'} mode`}
    >
      <span aria-hidden="true">{dark ? '☀' : '☾'}</span>
      {dark ? 'Light' : 'Dark'}
    </button>
  )
}

function App() {
  const [theme, setTheme] = useState(() => {
    try {
      const saved = localStorage.getItem('theme')
      if (saved === 'light' || saved === 'dark') return saved
    } catch { /* storage unavailable */ }
    return window.matchMedia?.('(prefers-color-scheme: dark)').matches ? 'dark' : 'light'
  })
  const [file, setFile] = useState(null)
  const [preview, setPreview] = useState('')
  const [result, setResult] = useState(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState('')
  const [dragging, setDragging] = useState(false)
  const inputRef = useRef(null)

  useEffect(() => {
    document.documentElement.dataset.theme = theme
    try { localStorage.setItem('theme', theme) } catch { /* ignore */ }
  }, [theme])

  useEffect(() => () => preview && URL.revokeObjectURL(preview), [preview])

  function choose(selected) {
    if (!selected) return
    if (!['image/png', 'image/jpeg'].includes(selected.type)) {
      setError('Please select a PNG or JPG image.')
      return
    }
    if (selected.size > MAX_MB * 1024 * 1024) {
      setError(`Image must be smaller than ${MAX_MB} MB.`)
      return
    }
    setFile(selected)
    setPreview(URL.createObjectURL(selected))
    setResult(null)
    setError('')
  }

  async function analyze() {
    if (!file) return setError('Please choose a chest X-ray image first.')
    setLoading(true)
    setError('')
    setResult(null)
    try {
      const body = new FormData()
      body.append('file', file)
      const response = await fetch(API_URL, { method: 'POST', body })
      const data = await response.json().catch(() => null)
      if (!response.ok || !data) throw new Error(data?.message || 'Prediction failed.')
      setResult(data)
    } catch (err) {
      setError(
        err instanceof TypeError
          ? 'Could not reach the server. Check that Spring Boot and MATLAB are running.'
          : err.message || 'Prediction failed.',
      )
    } finally {
      setLoading(false)
    }
  }

  const topKey = result ? norm(result.disease) : ''
  const showCompare = loading || Boolean(result)
  const topItem = result
    ? CLASSES.find((c) => norm(c.label) === topKey || norm(c.key) === topKey)
    : null
  const topPct = topItem ? toPct(result.classScores?.[topItem.key]) : null

  return (
    <div className="app">
      <header className="nav">
        <div className="container nav-inner">
          <a className="brand" href="/">
            <img className="brand-logo" src={heroImage} alt="PulmoPredict logo" />
            <span className="brand-text"><span>PulmoPredict : </span>Chest X-ray Image Enhancement And Classification Using Deep Learning</span>
          </a>
          <div className="nav-actions">
            <span className="badge">Research prototype</span>
            <ThemeToggle theme={theme} onToggle={() => setTheme(theme === 'dark' ? 'light' : 'dark')} />
          </div>
        </div>
      </header>

      <section className="hero">
        <div className="container">
          <h2>Smarter Lung X-Ray Analysis with Deep Learning</h2>
          <p>
            PulmoPredict is an academic research prototype that enhances chest 
            X-ray images and uses an Deep Learning classification model developed with MATLAB to classify
            four categories: Normal, Pneumonia, Tuberculosis, and Pleural
            Effusion. Explore image enhancement and experimental model predictions
            through an interactive web interface. This system is for educational
            and research purposes only and is not intended for medical diagnosis
            or clinical decision-making.
          </p>
        </div>
      </section>

      <main className="container stack">
        {/* ---------- Section 1: upload (+ slider after analysis) ---------- */}
        <section className="card" aria-labelledby="upload-h">
          <div className={`split${showCompare ? ' split-stretch' : ''}`}>
            <div className="col col-upload">
              <h2 id="upload-h"><span className="num">1</span> Upload X-ray</h2>
              {!showCompare && (
                <p className="muted upload-desc">
                  Upload a chest X-ray to enhance it automatically and view the
                  model&rsquo;s four-class output: Normal, Pneumonia, Tuberculosis or
                  Pleural Effusion.
                </p>
              )}
              <div
                className={`dropzone${showCompare ? ' compact' : ''}${dragging ? ' dragging' : ''}`}
                role="button"
                tabIndex={0}
                onClick={() => inputRef.current?.click()}
                onKeyDown={(e) => (e.key === 'Enter' || e.key === ' ') && inputRef.current?.click()}
                onDragOver={(e) => { e.preventDefault(); setDragging(true) }}
                onDragLeave={() => setDragging(false)}
                onDrop={(e) => { e.preventDefault(); setDragging(false); choose(e.dataTransfer.files?.[0]) }}
              >
                {preview ? (
                  <img src={preview} alt="Selected chest X-ray preview" />
                ) : (
                  <>
                    <span className="drop-icon">↑</span>
                    <strong>Drag &amp; drop an X-ray here</strong>
                    <span>or click to browse</span>
                  </>
                )}
                <input
                  ref={inputRef}
                  type="file"
                  accept="image/png,image/jpeg"
                  hidden
                  onChange={(e) => { choose(e.target.files?.[0]); e.target.value = '' }}
                />
              </div>
              {file && <p className="file-name">{file.name}</p>}
            </div>

            {showCompare && (
              <div className="col col-compare">
                <div className="col-head">
                  <h3 className="sub">Original Vs Enhanced</h3>
                  {!loading && result?.enhancedImage && (
                    <a className="ghost" href={result.enhancedImage} download="enhanced-xray.png">
                      ↓ Download
                    </a>
                  )}
                </div>
                {loading && (
                  <div className="state"><div className="spinner" /><p>Enhancing and analyzing your image…</p></div>
                )}
                {!loading && result?.enhancedImage && preview && (
                  <CompareSlider original={preview} enhanced={result.enhancedImage} />
                )}
                {!loading && result && !result.enhancedImage && (
                  <div className="state"><p>The backend did not return an enhanced image.</p></div>
                )}
              </div>
            )}
          </div>

          <div className="actions">
            <button className="primary" onClick={analyze} disabled={!file || loading}>
              {loading ? 'Analyzing…' : 'Analyze Lung Disease'}
            </button>
            <p className="muted small">
              PNG or JPG · up to {MAX_MB} MB. Use only images you are authorized to process.
            </p>
            {error && <div className="error" role="alert">{error}</div>}
          </div>
        </section>

        {/* ---------- Section 2: result bar, 2x2 classes + Grad-CAM ---------- */}
        {result && !loading && (
          <>
            <section className="card" aria-labelledby="results-h">
              <div className="result-head">
                <h2 id="results-h"><span className="num">2</span> Result</h2>
                <div className="lead">
                  <span className="eyebrow">Leading Classification</span>
                  <h3>{result.disease}</h3>
                  <p>Model score <b>{fmt(result.confidence)}</b></p>
                </div>
              </div>

              <div className="split split-stretch">
                <div className="col col-scores">
                  <div className="scores">
                    {CLASSES.map((c) => {
                      const raw = result.classScores?.[c.key]
                      const p = toPct(raw)
                      const top = norm(c.label) === topKey || norm(c.key) === topKey
                      let why = 'Score not available.'
                      if (p !== null && top) {
                        why = `${p.toFixed(2)}% is the highest of the four scores, so this is the leading class.`
                      } else if (p !== null && topPct !== null) {
                        why = `${p.toFixed(2)}% is ${(topPct - p).toFixed(2)} points below the leading class (${topItem.label}), so the image matched this class less closely.`
                      } else if (p !== null) {
                        why = `${p.toFixed(2)}% is this class's share of the model output.`
                      }
                      return (
                        <div className={`score${top ? ' top' : ''}`} key={c.key}>
                          <span>{c.label}</span>
                          <strong>{fmt(raw)}</strong>
                          <div className="track"><div style={{ width: `${p ?? 0}%` }} /></div>
                          <p className="score-def">{c.definition}</p>
                          <p className="score-why"><b>Why {p !== null ? `${p.toFixed(2)}%` : 'this score'}:</b> {why}</p>
                        </div>
                      )
                    })}
                  </div>
                </div>

                <figure className="col col-visual gradcam">
                  <div className="col-head">
                    <h3 className="sub">Grad-CAM Overlay</h3>
                    {result.affectedImage && (
                      <a className="ghost" href={result.affectedImage} download="gradcam-overlay.png">
                        ↓ Download
                      </a>
                    )}
                  </div>
                  {result.affectedImage ? (
                    <>
                      <div className="frame">
                        <img src={result.affectedImage} alt="Experimental Grad-CAM overlay on the chest X-ray" />
                      </div>
                      <figcaption className="muted small">
                        Experimental. Highlighting does not establish the location or
                        extent of disease.
                      </figcaption>
                    </>
                  ) : (
                    <div className="state"><p>No Grad-CAM overlay was returned by the backend.</p></div>
                  )}
                </figure>
              </div>

              {result.localizationNote && <p className="muted small note-line">{result.localizationNote}</p>}
              <p className="muted small note-line">
                {result.message || 'Educational prototype output; not a clinical diagnosis.'}
              </p>
            </section>

            <Interpretation disease={result.disease} />
          </>
        )}
      </main>

      <footer className="footer">
        <div className="container">
          <p>
            <b>Important:</b> This prototype is not a medical diagnostic tool. Outputs
            are experimental and must not guide diagnosis or treatment. Consult a
            qualified healthcare professional.
          </p>
          <span>PulmoPredict · Academic project</span>
        </div>
      </footer>
    </div>
  )
}

export default App