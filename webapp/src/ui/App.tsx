
import React, { useState } from 'react'
import { REST_API_URL, WS_URL, AGENT_ALIAS_ARN } from '../config'

export const App: React.FC = () => {
  const [input, setInput] = useState('We expect 4000 arrivals at 19:00 via trains. Suggest actions.')
  const [output, setOutput] = useState('')
  const [status, setStatus] = useState('disconnected')

  async function ask() {
    const res = await fetch(REST_API_URL + 'chat', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ agentAliasArn: AGENT_ALIAS_ARN, inputText: input, sessionId: 'demo' })
    })
    const data = await res.json()
    setOutput(data.content || JSON.stringify(data))
  }

  function connectWs() {
    const ws = new WebSocket(WS_URL)
    ws.onopen = () => setStatus('connected')
    ws.onclose = () => setStatus('disconnected')
    ws.onmessage = (evt) => console.log('WS:', evt.data)
  }

  async function sendIngest(delta:number) {
    await fetch(REST_API_URL + 'ingest', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ event_id: 'DEMO-2025-01', zone_id: 'Z-CENTER', delta })
    })
  }

  return (
    <div style={{maxWidth: 900, margin: '2rem auto', fontFamily: 'system-ui'}}>
      <h1>Crowd Control AI (AWS-only)</h1>
      <div style={{display:'flex', gap: 8}}>
        <textarea value={input} onChange={e=>setInput(e.target.value)} rows={5} style={{flex:1}} />
        <div>
          <button onClick={ask}>Ask Agent</button>
          <button onClick={connectWs}>Connect WS ({status})</button>
          <div style={{marginTop:12}}>
            <button onClick={()=>sendIngest(+1)}>Simulate +1</button>
            <button onClick={()=>sendIngest(-1)}>Simulate -1</button>
          </div>
        </div>
      </div>
      <h3>Answer</h3>
      <pre style={{whiteSpace:'pre-wrap', background:'#111', color:'#0f0', padding:12}}>{output}</pre>
      <p style={{opacity:.7}}>Hook Amazon Location + MapLibre for zone polygons and color-fill by occupancy.</p>
    </div>
  )
}
