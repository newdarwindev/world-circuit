/* Original, decorative venue art. Each invocation namespaces its gradient IDs. */
(() => {
  'use strict';
  const frame = scene => {
    scene = scene.replace(/<path fill="#[0-9a-fA-F]{6}" d="M0 0h480v180H0z"\/>/, '<rect width="480" height="180" fill="@sky@"/>');
    return scene.replace('<rect width="480" height="180" fill="@sky@"/>', '<rect width="480" height="180" fill="@sky@"/><ellipse cx="240" cy="58" rx="220" ry="120" fill="@haze@" opacity=".2"/><circle cx="44" cy="39" r="2" fill="#fff1c4" opacity=".75"/><circle cx="427" cy="31" r="2.5" fill="#fff1c4" opacity=".7"/><circle cx="386" cy="71" r="1.8" fill="#fff1c4" opacity=".65"/>');
  };
  const scenes = Object.freeze({
    'portal-arcade': frame(`
      <path fill="#102d40" d="M0 0h480v180H0z"/><path fill="#164457" d="M0 104 52 66h49v38l57-48h63v48l52-31h43v31l58-50h106v126H0z"/>
      <path fill="#1a6270" d="M0 130h480v50H0z"/><path fill="#267e83" d="M0 145h480v35H0z"/>
      <path d="M0 154h480M58 130v50m74-50v50m75-50v50m78-50v50m74-50v50m73-50v50" stroke="#46b5a7" stroke-width="2" opacity=".52"/>
      <path d="M30 78v-39h42v39m-31 0V53h20v25M93 91V25h52v66m-39 0V43h25v48M355 82V21h67v61m-51 0V37h35v45" fill="#0c2637" stroke="#47b9ad" stroke-width="4" stroke-linejoin="round"/>
      <path d="M37 64h7m-7 9h7m-7 9h7m65-43h9m-9 13h9m-9 13h9m0 13h9m245-42h8m-8 13h8m-8 13h8" stroke="#a2f2d8" stroke-width="4" stroke-linecap="round"/>
      <ellipse cx="239" cy="96" rx="61" ry="68" fill="#10283b" stroke="#72f4d2" stroke-width="7"/>
      <ellipse cx="239" cy="96" rx="49" ry="57" fill="#217f82" stroke="#e1ffc5" stroke-width="3"/>
      <path d="M202 112q34-46 72 0" fill="none" stroke="#62f9d8" stroke-width="5" stroke-linecap="round"/>
      <path d="M183 143h112l-13 13H196z" fill="#ffd274" stroke="#10283b" stroke-width="5" stroke-linejoin="round"/>
      <path d="M191 126 177 114m117 12 14-12" stroke="#baffeb" stroke-width="4" stroke-linecap="round"/>
      <g stroke="#10283b" stroke-width="5" stroke-linejoin="round">
        <path fill="#e9ffe0" d="m218 88-10 6 9 5m35-11 10 6-9 5"/><path fill="#9bf4d6" d="m239 92-7 10 7 4 7-4z"/>
        <path fill="#d7b66b" d="M224 108q15 12 30 0l-4 18-11 8-11-8z"/><path fill="#20394a" d="M219 133h39v7h-39z"/>
      </g>
      <path d="m225 110 6 5 8-5 8 5 7-5m-26 19-6 7m31-7 6 7" fill="none" stroke="#7dcaa5" stroke-width="3" stroke-linecap="round"/>
      <path d="m170 39 5 10 10 5-10 5-5 10-5-10-10-5 10-5zm134 2 4 8 8 4-8 4-4 8-4-8-8-4 8-4z" fill="#fff3a9"/>
      <circle cx="187" cy="76" r="4" fill="#ffe681"/><circle cx="291" cy="71" r="3" fill="#fff6c2"/>
      <ellipse cx="239" cy="154" rx="89" ry="12" fill="#09263a" opacity=".62"/>
      <path d="M137 153q22-18 44 0-22 13-44 0m118 1q22-18 44 0-22 13-44 0" fill="#55c998" stroke="#173d50" stroke-width="4"/><path d="m157 148 7-3m111 3 7-3" stroke="#d7ffc4" stroke-width="3" stroke-linecap="round"/>
      <g stroke="#10283b" stroke-width="4" stroke-linejoin="round">
        <path fill="#70d997" d="M204 128q-5 8-4 17l-13 7q-3 4 2 6h92q5-3 0-6l-13-7q1-10-5-17z"/>
        <path fill="#8bedaa" d="M195 132q-3-24 16-28 9-14 21 0 10-13 21 0 19 5 16 28-18 10-38 10t-36-10z"/>
        <circle cx="216" cy="105" r="11" fill="#b6ffc0"/><circle cx="248" cy="105" r="11" fill="#b6ffc0"/>
        <circle cx="217" cy="106" r="4" fill="#15364a" stroke="none"/><circle cx="249" cy="106" r="4" fill="#15364a" stroke="none"/>
        <path fill="none" stroke="#174056" stroke-width="3" d="M220 123q12 12 25 0"/>
      </g><path d="m207 137-10 9m57-9 10 9" stroke="#174056" stroke-width="4" stroke-linecap="round"/>
    `),
    'zoo-shift': frame(`
      <path fill="#102a3a" d="M0 0h480v180H0z"/><path fill="#164552" d="M0 0h480v31H0z"/>
      <path d="M0 30h480M0 144h480" stroke="#62d4b4" stroke-width="5"/>
      <path fill="#235e63" stroke="#0b2637" stroke-width="6" d="M22 39h104v48H22zm170 0h101v48H192zm169 0h104v48H361z"/>
      <path d="M42 52h64m-64 14h48m-48 13h60m90-27h61m-61 14h49m-49 13h62m86-27h65m-65 14h50m-50 13h62" stroke="#8de5c2" stroke-width="5" stroke-linecap="round"/>
      <path d="M72 88v30q0 14 16 14h278q18 0 18-16V88" fill="none" stroke="#f0ae6b" stroke-width="12" stroke-linecap="round"/>
      <path d="M72 103v15q0 14 16 14h278q18 0 18-16v-9" fill="none" stroke="#ffd987" stroke-width="4" stroke-linecap="round"/>
      <path fill="#d77951" stroke="#0b2637" stroke-width="5" stroke-linejoin="round" d="m214 100 55 0 4 42-59 0z"/>
      <path fill="#ffc67a" stroke="#0b2637" stroke-width="4" d="m213 100 13-14h45l-2 14z"/>
      <path d="M226 116h31m-31 11h23" stroke="#ffe9b9" stroke-width="4" stroke-linecap="round"/>
      <path fill="#dff8cc" stroke="#0b2637" stroke-width="6" stroke-linejoin="round" d="m148 109 14-17 14 17v22q-14 15-28 0z"/>
      <path fill="#b5e7b3" stroke="#0b2637" stroke-width="5" d="M147 109q15-11 30 0l-4 13h-23z"/>
      <path d="m155 122 6 2 6-2m-19 21-10 8m29-8 8 8" fill="none" stroke="#438a70" stroke-width="4" stroke-linecap="round"/>
      <circle cx="157" cy="116" r="2.7" fill="#133344"/><circle cx="168" cy="116" r="2.7" fill="#133344"/>
      <path d="M285 146h101" stroke="#f7d783" stroke-width="6" stroke-linecap="round"/><path d="m296 139 10 7-10 7m25-14 10 7-10 7m25-14 10 7-10 7" fill="none" stroke="#fff0bd" stroke-width="3"/>
      <path d="M19 155h442" stroke="#0b2637" stroke-width="8" stroke-linecap="round"/><circle cx="55" cy="155" r="7" fill="#61d9bd"/><circle cx="425" cy="155" r="7" fill="#61d9bd"/>
      <path d="m146 83 7-15 7 15m0 0 6-12 6 12" fill="#fff1a9" stroke="#0b2637" stroke-width="3" stroke-linejoin="round"/>
      <ellipse cx="146" cy="146" rx="56" ry="9" fill="#0a2635" opacity=".55"/><path d="M117 100h60v39q-4 9-30 9t-30-9z" fill="#1d4455" stroke="#0b2637" stroke-width="5"/>
      <path d="M122 105q25-20 50 0l-6 20h-38z" fill="#b6efca" stroke="#0b2637" stroke-width="4"/>
      <rect x="130" y="79" width="36" height="33" rx="12" fill="#c9f5ca" stroke="#0b2637" stroke-width="5"/><path d="M147 80V65m0 0q10-12 16 0" fill="none" stroke="#ffd783" stroke-width="4" stroke-linecap="round"/>
      <circle cx="140" cy="94" r="4" fill="#133344"/><circle cx="156" cy="94" r="4" fill="#133344"/><path d="M139 104q9 8 18 0" fill="none" stroke="#438a70" stroke-width="3" stroke-linecap="round"/>
      <path d="m126 122-17 13m51-13 16 13" stroke="#0b2637" stroke-width="5" stroke-linecap="round"/><path d="M137 145v7m22-7v7" stroke="#ffd987" stroke-width="5" stroke-linecap="round"/>
    `),
    'game-mutation': frame(`
      <path fill="#211c3d" d="M0 0h480v180H0z"/><path fill="#3e315f" d="M0 118 96 47l77 71 75-82 112 82 65-60 55 40v82H0z"/>
      <path d="M0 145h480m-420 0 45-24m43 24 42-35m59 35 39-28m63 28 48-24m54 24 43-22" fill="none" stroke="#8d77bc" stroke-width="3" opacity=".7"/>
      <circle cx="239" cy="83" r="62" fill="#171831" stroke="#bda8fb" stroke-width="6"/><circle cx="239" cy="83" r="51" fill="#7159a0" stroke="#f4deff" stroke-width="3"/>
      <path d="M239 32a51 51 0 0 0 0 102z" fill="#ffb876"/><path d="M239 33a50 50 0 0 1 0 100z" fill="#7af1db"/>
      <path d="M239 31v104" stroke="#211c3d" stroke-width="5"/>
      <path fill="#fff3c4" stroke="#211c3d" stroke-width="5" stroke-linejoin="round" d="m238 53 9 18 20 3-15 14 4 20-18-10-18 10 4-20-15-14 20-3z"/>
      <path d="M112 119h71m114 0h71" stroke="#c7b3ff" stroke-width="5" stroke-linecap="round"/>
      <path d="M146 119v-40m-20 40V91m40 28V91m164 28V91m40 28V79" stroke="#2d2349" stroke-width="10" stroke-linecap="round"/>
      <path d="M117 83q28-28 57 0" fill="none" stroke="#ffe3a0" stroke-width="4" stroke-linecap="round"/>
      <path d="M307 82q27-27 55 0" fill="none" stroke="#91ffe6" stroke-width="4" stroke-linecap="round"/>
      <path d="m123 73-8 10 13 2m230-12 8 10-13 2" fill="none" stroke="#fff0bd" stroke-width="4" stroke-linejoin="round"/>
      <path d="M198 152h82" stroke="#f1a872" stroke-width="7" stroke-linecap="round"/><path d="M212 149v-12m55 12v-12" stroke="#fff0bd" stroke-width="4"/>
      <circle cx="79" cy="52" r="4" fill="#ffe18e"/><circle cx="387" cy="45" r="5" fill="#a2f3e6"/><path d="m337 25 5 9 10 1-7 7 2 10-10-5-9 5 2-10-7-7 10-1z" fill="#e7d0ff"/>
      <path d="M105 25v72" stroke="#392c5a" stroke-width="5"/><path d="M92 36h26l-4 9v20q-9 10-18 0V45z" fill="#ffd47c" stroke="#37294f" stroke-width="4"/>
      <path d="M96 43h18v19q-9 7-18 0z" fill="#fff0aa"/><ellipse cx="106" cy="66" rx="27" ry="31" fill="@glow@" opacity=".56"/>
      <path d="M378 147q18-18 36 0" fill="none" stroke="#251d3d" stroke-width="6"/><circle cx="397" cy="131" r="9" fill="#fff0a8"/><path d="m397 117 5 8h-10z" fill="#fff0a8"/>
    `),
    'camera-tag': frame(`
      <path fill="#11263d" d="M0 0h480v180H0z"/><path fill="#1a3d54" d="M0 0h480v28H0z"/>
      <path d="M0 29h480M18 0v180m444-180v180" stroke="#78d4cb" stroke-width="4"/>
      <path fill="#20394d" stroke="#0a1c30" stroke-width="5" d="M22 45h86v35H22zm353 0h82v35h-82zM22 95h86v35H22zm353 0h82v35h-82z"/>
      <path d="M35 57h60m-60 10h50m-50 10h63m289-20h54m-54 10h45m-45 10h57M35 108h60m-60 10h50m-50 10h63m289-20h54m-54 10h45m-45 10h57" stroke="#75b7b4" stroke-width="4" stroke-linecap="round"/>
      <path d="M109 86q128-69 260 3M112 145q125 42 251-18" fill="none" stroke="#57ced1" stroke-width="3" stroke-dasharray="7 8"/>
      <path d="M239 153V48" stroke="#e9c779" stroke-width="4" stroke-dasharray="5 7"/><path d="m230 56 9-15 9 15" fill="#fff2bc"/>
      <ellipse cx="180" cy="119" rx="27" ry="12" fill="#0b1c2d" opacity=".6"/>
      <path fill="#ffd47c" stroke="#0b1c2d" stroke-width="5" stroke-linejoin="round" d="M149 94 139 65l24 14q18-12 36 0l25-14-10 32v34q-32 24-65 0z"/>
      <path d="M147 92q31-20 64 0l-3 23q-28 20-58 0z" fill="#fff3d5" stroke="#0b1c2d" stroke-width="4"/>
      <ellipse cx="165" cy="99" rx="9" ry="13" fill="#12253a"/><ellipse cx="191" cy="99" rx="9" ry="13" fill="#12253a"/><circle cx="168" cy="95" r="3" fill="#fff"/><circle cx="194" cy="95" r="3" fill="#fff"/>
      <path fill="#e58c62" stroke="#0b1c2d" stroke-width="3" d="m178 107-7 8h14z"/>
      <path fill="#67d9c0" stroke="#0b1c2d" stroke-width="5" stroke-linejoin="round" d="m320 111 8-24 14 10 15-4 16 15-4 33-35 7-19-15z"/>
      <path fill="#d4f1cf" stroke="#0b1c2d" stroke-width="4" d="m330 102 18-7 18 10-6 18-29 2z"/>
      <circle cx="343" cy="108" r="3" fill="#173149"/><circle cx="358" cy="108" r="3" fill="#173149"/><path d="m347 116 7 3 6-3m-29 25-9 8m39-10 10 8" fill="none" stroke="#10273a" stroke-width="4" stroke-linecap="round"/>
      <path d="M215 83q20-21 42-8" fill="none" stroke="#ffeaa9" stroke-width="4" stroke-linecap="round"/><path d="m247 69 11 4-7 10" fill="none" stroke="#ffeaa9" stroke-width="4" stroke-linecap="round"/>
      <path d="M0 151h480" stroke="#a6ece2" stroke-width="2" opacity=".45"/><path d="M0 154h480v26H0z" fill="@ground@" opacity=".62"/>
      <path d="M129 153q-12-8-8-22 3-7 8-10 5 3 8 10 4 14-8 22z" fill="#ffe28b" stroke="#193047" stroke-width="4"/><path d="M124 125h10l-2-7h-6z" fill="#fff1bc" stroke="#193047" stroke-width="3"/><path d="M129 117v-8" stroke="#fff1bc" stroke-width="3"/>
      <path d="M299 147q0-19 19-26 20 7 20 26-18 9-39 0z" fill="#f1c16d" stroke="#0b1c30" stroke-width="5"/><path d="M309 127q9-10 18 0" fill="none" stroke="#fff2bd" stroke-width="3"/>
      <path d="M294 68q18 9 26 24" fill="none" stroke="#a2f8e9" stroke-width="4" stroke-linecap="round"/><circle cx="293" cy="67" r="5" fill="#a2f8e9"/>
      <path d="M193 34 115 153h160L207 34z" fill="@glow@" opacity=".4"/><ellipse cx="204" cy="151" rx="80" ry="9" fill="#08182a" opacity=".55"/>
      <g stroke="#0b1c30" stroke-width="4" stroke-linejoin="round">
        <path fill="#ffc55f" d="M332 119q-22-7-18-29l-14-7 17-7q5-17 22-18l7-15 12 15q21 0 27 19l16 5-13 12q4 21-17 28l-8 14h-24z"/>
        <path fill="#ffe19a" d="M330 100q2-23 25-23t25 23q-5 20-25 20t-25-20z"/>
        <circle cx="342" cy="96" r="4" fill="#24354b"/><circle cx="359" cy="96" r="4" fill="#24354b"/><path d="m345 105 6 4 6-4" fill="none" stroke="#583847" stroke-width="3"/>
      </g><path d="M330 126l-14 13m48-12 15 11m-34-7v14m22-13v13" stroke="#0b1c30" stroke-width="5" stroke-linecap="round"/>
      <path d="m142 73-10-13 20 7q13-11 26 0l19-7-9 20v22q-18 14-37 0z" fill="#ffdf83" stroke="#0b1c30" stroke-width="4" stroke-linejoin="round"/>
      <path d="M148 81q11-9 22 0l-2 12q-9 8-18 0z" fill="#fff5da" stroke="#0b1c30" stroke-width="3"/><circle cx="155" cy="85" r="4" fill="#15263c"/><circle cx="164" cy="85" r="4" fill="#15263c"/><path d="m160 91-4 4h8z" fill="#e98d65"/>
      <path d="M150 102 139 113m34-11 12 11m-27-6v13m13-13v13" stroke="#0b1c30" stroke-width="4" stroke-linecap="round"/>
    `),
    'world-anarchy': frame(`
      <path fill="#3c263d" d="M0 0h480v180H0z"/><path fill="#773d49" d="M0 111 58 49l45 33 69-62 65 72 58-59 58 64 56-49 71 55v77H0z"/>
      <path fill="#f16f58" d="M0 135q54-20 104 0t100 0 101 0 90 0 85 0v45H0z"/><path d="M0 148q55-20 104 0t100 0 101 0 90 0 85 0m-430 19q52-16 104 0t100 0 101 0 90 0 85 0" fill="none" stroke="#ffb35d" stroke-width="5"/>
      <path d="m22 130 45-47 27 31 31-36 38 52m163 0 39-51 33 39 30-30 45 45" fill="none" stroke="#542e40" stroke-width="6" stroke-linejoin="round"/>
      <path fill="#ffd47b" stroke="#18253a" stroke-width="5" stroke-linejoin="round" d="M205 125h68l-7 19h-54z"/><path d="M216 132h46" stroke="#fff1be" stroke-width="4" stroke-linecap="round"/>
      <path d="M240 110v-32" stroke="#19263a" stroke-width="5"/><path fill="#ffd887" stroke="#19263a" stroke-width="4" d="M240 78q-18-20 0-36 18 16 0 36"/>
      <path fill="#aaf1c9" stroke="#18253a" stroke-width="5" stroke-linejoin="round" d="M192 62 176 39l26 7q12-13 26 0l26-8-12 28v30q-24 20-48 0z"/>
      <path fill="#defacb" stroke="#18253a" stroke-width="4" d="M193 61q22-15 45 0l-4 17q-18 15-37 0z"/>
      <circle cx="207" cy="67" r="4" fill="#193047"/><circle cx="224" cy="67" r="4" fill="#193047"/><path d="m212 75 4 4 5-4" fill="none" stroke="#193047" stroke-width="3" stroke-linecap="round"/>
      <path d="M193 96 176 106m50-10 15 10" stroke="#18253a" stroke-width="5" stroke-linecap="round"/><path d="M202 103v14m26-14v14" stroke="#18253a" stroke-width="5" stroke-linecap="round"/>
      <path d="m128 60 7-15 7 15m175-22 6-13 6 13m80 38 6-13 6 13" fill="#fff0a1"/><path d="M83 94h8m248-19h9m-167-7h7" stroke="#ffdb82" stroke-width="5" stroke-linecap="round"/>
    `),
    'windowball': frame(`
      <path fill="#102a3d" d="M0 0h480v180H0z"/>
      <path fill="#145866" d="M0 0h156v180H0z"/><path fill="#42325f" d="M162 0h156v180H162z"/><path fill="#813e4b" d="M324 0h156v180H324z"/>
      <path d="M156 0v180m6-180v180m156-180v180m6-180v180" stroke="#0b1d30" stroke-width="6"/>
      <path d="M0 126h156m-156 0 78-45 78 45m6 0h156m-156 0 78-45 78 45m6 0h156m-156 0 78-45 78 45" fill="none" stroke="#80d8c8" stroke-width="3" opacity=".7"/>
      <path d="M25 154h106m42 0h106m42 0h106" stroke="#d3b8f2" stroke-width="3" opacity=".7"/>
      <path d="M78 144q55-37 104-13t95-23q47-27 97 8" fill="none" stroke="#fff0bb" stroke-width="5" stroke-linecap="round" stroke-dasharray="4 9"/>
      <path d="M90 136q50-34 91-14" fill="none" stroke="#78f3d6" stroke-width="8" stroke-linecap="round"/>
      <path d="M249 115q51-35 100-4" fill="none" stroke="#ff9b77" stroke-width="8" stroke-linecap="round"/>
      <circle cx="240" cy="102" r="34" fill="#18263d" stroke="#f8e5b1" stroke-width="5"/><circle cx="240" cy="102" r="24" fill="#f6c86c" stroke="#fff6d1" stroke-width="3"/>
      <path d="m228 103 10-12 11 10 10-8-7 18-13 8z" fill="#fff4c4" stroke="#183047" stroke-width="4" stroke-linejoin="round"/>
      <path d="M221 47v25m38-25v25m-19-45v25" stroke="#d5baf2" stroke-width="4" stroke-linecap="round"/><circle cx="221" cy="43" r="5" fill="#72f0d4"/><circle cx="259" cy="43" r="5" fill="#ff9b77"/>
      <path d="M57 169h366" stroke="#0b1e30" stroke-width="8" stroke-linecap="round"/>
    `),
    'perspective-break': frame(`
      <path fill="#251d42" d="M0 0h480v180H0z"/><path fill="#473565" d="M0 0h480v110L0 48z"/>
      <path d="M0 180 225 63l255 117M80 180 226 67l174 113m-265 0 91-110 81 110m-21-110 16 110M0 143h480m-385-28h289m-209-35h127" fill="none" stroke="#a38bc8" stroke-width="3" opacity=".7"/>
      <path d="M34 138h81l31-20h76l34 20h77l29-17h83v21H34z" fill="#8671ad" stroke="#16162e" stroke-width="5" stroke-linejoin="round"/>
      <path d="M61 140v-18m27 18v-18m64-1V97m27 24V92m62 48v-20m27 20v-20m74-1V97m26 25v-20m70 20v-19" stroke="#e4c7fb" stroke-width="4"/>
      <path fill="#80e8d1" stroke="#181a31" stroke-width="5" stroke-linejoin="round" d="M168 91V64l13-14 13 14v27q-13 16-26 0z"/>
      <path fill="#b4f7de" stroke="#181a31" stroke-width="4" d="M168 65q13-12 26 0l-3 12h-20z"/><circle cx="177" cy="68" r="2.5" fill="#17243a"/><circle cx="185" cy="68" r="2.5" fill="#17243a"/>
      <path d="m169 86-13 12m39-12 13 12m-29-3v15m14-15v15" stroke="#182039" stroke-width="5" stroke-linecap="round"/>
      <path fill="#ffc679" stroke="#181a31" stroke-width="5" stroke-linejoin="round" d="M303 112V85l12-13 12 13v27q-12 13-24 0z"/>
      <path fill="#ffe4ae" stroke="#181a31" stroke-width="4" d="M302 86q13-11 26 0l-3 11h-20z"/><circle cx="311" cy="89" r="2.5" fill="#17243a"/><circle cx="319" cy="89" r="2.5" fill="#17243a"/>
      <path d="m304 107-11 10m34-10 11 10m-24-3v12m13-12v12" stroke="#182039" stroke-width="5" stroke-linecap="round"/>
      <path d="M339 63q27-30 58-8" fill="none" stroke="#a7ffea" stroke-width="4" stroke-linecap="round"/><path d="m390 45 9 11-14 2" fill="none" stroke="#fff1b8" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>
      <path d="m35 47 5 10 10 2-8 7 2 11-9-6-9 6 2-11-8-7 11-2z" fill="#fff0b1"/><circle cx="431" cy="51" r="5" fill="#9feedd"/>
      <path d="M0 146q44-10 88 0t88 0 88 0 88 0 88 0 40 0v34H0z" fill="@ground@" opacity=".8"/><path d="M0 146q44-10 88 0t88 0 88 0 88 0 88 0 40 0" fill="none" stroke="#ffd08a" stroke-width="3" opacity=".7"/>
      <ellipse cx="226" cy="153" rx="73" ry="10" fill="#132137" opacity=".58"/>
      <path d="M209 145q-15-19-8-35 3-8 12-11 9 3 12 11 7 16-8 35z" fill="#8cf0d3" stroke="#18253a" stroke-width="4"/><path d="m204 107-8-12 16 6 13-6-7 14" fill="#b4f9de" stroke="#18253a" stroke-width="3"/>
      <circle cx="209" cy="112" r="4" fill="#18253a"/><circle cx="220" cy="112" r="4" fill="#18253a"/><path d="m210 121 5 4 5-4" fill="none" stroke="#18253a" stroke-width="3"/>
      <path d="M284 145q-17-22-8-39 4-8 14-11 10 3 14 11 9 17-8 39z" fill="#ffc778" stroke="#18253a" stroke-width="4"/><path d="m278 103-7-11 18 6 14-7-7 14" fill="#ffe3aa" stroke="#18253a" stroke-width="3"/>
      <circle cx="284" cy="108" r="4" fill="#18253a"/><circle cx="296" cy="108" r="4" fill="#18253a"/><path d="m285 117 5 4 5-4" fill="none" stroke="#18253a" stroke-width="3"/>
      <path d="M228 90q25-25 52-4" fill="none" stroke="#fff0bd" stroke-width="4" stroke-linecap="round"/><path d="m273 79 10 6-10 5" fill="none" stroke="#fff0bd" stroke-width="4" stroke-linejoin="round"/>
      <path d="M79 38a17 17 0 1 0 20 24A20 20 0 1 1 79 38z" fill="#fff0bd"/><circle cx="111" cy="53" r="2" fill="#f9dba6"/><circle cx="127" cy="38" r="2.5" fill="#fff0bd"/>
      <path d="M29 138q88-47 172 0t169 0q41-22 80-2" fill="none" stroke="#c8a7ff" stroke-width="14" stroke-linecap="round"/><path d="M29 133q88-47 172 0t169 0q41-22 80-2" fill="none" stroke="#f3d8ff" stroke-width="4" stroke-linecap="round"/>
      <path d="M39 144v15m58-30 7 18m57-10 3 22m58-10v15m58-18 4 19m58-21 8 21m55-34 9 17m48-21 9 16" stroke="#e2c5ff" stroke-width="3" opacity=".8"/>
      <ellipse cx="239" cy="160" rx="176" ry="7" fill="#18162c" opacity=".6"/>
    `),
    'director-cut': frame(`
      <path fill="#3b273d" d="M0 0h480v180H0z"/><path fill="#63384c" d="M0 0h480v105H0z"/>
      <path d="M0 26h480M0 98h480" stroke="#e18372" stroke-width="4"/>
      <path d="M61 27v69m91-69v69m91-69v69m91-69v69m91-69v69" stroke="#241c34" stroke-width="8"/>
      <path d="M69 34h59m-59 52h59m33-52h59m-59 52h59m33-52h59m-59 52h59m33-52h59m-59 52h59" stroke="#ffca7e" stroke-width="4" stroke-linecap="round"/>
      <path fill="#e9a861" stroke="#211b35" stroke-width="6" stroke-linejoin="round" d="M103 119h274v43H103z"/><path fill="#c77b55" stroke="#211b35" stroke-width="5" d="M126 116v-23h25v23m179 0v-23h25v23"/>
      <path d="M131 129h220m-220 14h220" stroke="#fff0b7" stroke-width="4" stroke-dasharray="10 8"/>
      <path d="M76 155h326" stroke="#1d1a31" stroke-width="9" stroke-linecap="round"/>
      <path fill="#a9f0d2" stroke="#1d1a31" stroke-width="6" stroke-linejoin="round" d="M213 78 196 55l26 6q18-15 36 0l28-6-16 25v35q-28 22-57 0z"/>
      <path fill="#d8f8d1" stroke="#1d1a31" stroke-width="5" d="M215 79q24-17 48 0l-5 18q-19 14-38 0z"/>
      <ellipse cx="230" cy="85" rx="6" ry="9" fill="#19243a"/><ellipse cx="248" cy="85" rx="6" ry="9" fill="#19243a"/><circle cx="232" cy="82" r="2.5" fill="#fff"/><circle cx="250" cy="82" r="2.5" fill="#fff"/>
      <path d="m234 97 6 4 6-4m-28 16-14 13m48-13 15 13m-37-3v17m19-17v17" fill="none" stroke="#1d1a31" stroke-width="5" stroke-linecap="round"/>
      <path fill="#ff9b78" stroke="#1d1a31" stroke-width="5" stroke-linejoin="round" d="m284 104 12-13 12 13v21q-12 14-24 0z"/>
      <path d="M287 109q9-7 18 0m-18 8q9-7 18 0" fill="none" stroke="#fff0bd" stroke-width="3" stroke-linecap="round"/>
      <circle cx="191" cy="64" r="4" fill="#fff0ab"/><path d="m296 41 5 10 11 1-8 7 2 11-10-6-9 6 2-11-8-7 10-1z" fill="#fff0ab"/>
      <path d="M38 70h34m336 0h34" stroke="#f3b885" stroke-width="5" stroke-linecap="round"/><path d="m64 63 11 7-11 7m336-14-11 7 11 7" fill="none" stroke="#ffe7b5" stroke-width="4"/>
    `),
  });
  const palettes = Object.freeze({
    'portal-arcade': ['#102b40', '#176d77', '#248f84', '#70f0d2', '#ffcf77'],
    'zoo-shift': ['#102a3a', '#1d5967', '#327c72', '#74e2c6', '#ffcb7c'],
    'game-mutation': ['#251c3d', '#564276', '#8769a5', '#c7a5fa', '#ffc67d'],
    'camera-tag': ['#11263d', '#204966', '#397183', '#79ddd0', '#ffd16d'],
    'world-anarchy': ['#3c263d', '#75414b', '#b6514c', '#ff9b65', '#ffd278'],
    'windowball': ['#102a3d', '#176975', '#6c5594', '#bb6a59', '#ffcf72'],
    'perspective-break': ['#251d42', '#44335f', '#665183', '#b39ade', '#ffe2a0'],
    'director-cut': ['#3b273d', '#6b394d', '#9c4f50', '#ed8a68', '#ffd07c'],
  });
  let instance = 0;
  const art = modeId => {
    const scene = scenes[modeId];
    if (!scene) return '';
    const [dark, middle, ground, light, accent] = palettes[modeId];
    const key = 'wcv' + (++instance).toString(36);
    const values = {
      sky: `url(#${key}-sky)`, ground: `url(#${key}-ground)`,
      haze: `url(#${key}-haze)`, glow: `url(#${key}-glow)`,
    };
    let body = scene;
    for (const [token, value] of Object.entries(values)) body = body.split('@' + token + '@').join(value);
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 480 180" role="img" aria-hidden="true" focusable="false" preserveAspectRatio="xMidYMid meet"><defs>
      <linearGradient id="${key}-sky" x1="0" y1="0" x2="0" y2="1"><stop stop-color="${dark}"/><stop offset=".58" stop-color="${middle}"/><stop offset="1" stop-color="${ground}"/></linearGradient>
      <linearGradient id="${key}-ground" x1="0" y1="0" x2="0" y2="1"><stop stop-color="${light}" stop-opacity=".8"/><stop offset=".4" stop-color="${ground}"/><stop offset="1" stop-color="${dark}"/></linearGradient>
      <linearGradient id="${key}-glow" x1="0" y1="0" x2="1" y2="1"><stop stop-color="${accent}" stop-opacity=".5"/><stop offset="1" stop-color="${light}" stop-opacity="0"/></linearGradient>
      <radialGradient id="${key}-haze"><stop stop-color="${light}" stop-opacity=".72"/><stop offset="1" stop-color="${light}" stop-opacity="0"/></radialGradient>
      </defs>${body}</svg>`;
  };
  Object.defineProperty(window, 'WCVenues', {
    value: Object.freeze({ art }),
    enumerable: false,
  });
})();
