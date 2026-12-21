// Local fixtures only. Run with XCH_LOAD=1 node supabase/tests/schema.cjs.
const assert = require('node:assert/strict');
async function bench(name, run) {
  for (const workers of [1, 10, 40]) {
    const times = [];
    let errors = 0;
    const start = performance.now();
    await Promise.all(Array.from({length: workers}, async (_, w) => {
      for (let i = w; i < 800; i += workers) {
        const t = performance.now();
        try { await run(i); } catch (e) {
          if (!errors++) console.error(e.message);
        }
        times.push(performance.now() - t);
      }
    }));
    const rate = Math.round(times.length * 1000 / (performance.now() - start));
    times.sort((a,b) => a-b);
    const ms = [50,95,99].map(p => times[Math.ceil(times.length*p/100)-1].toFixed(2));
    console.log(name, workers, times.length, errors, rate, ...ms);
    assert.equal(errors, 0);
  }
}
module.exports = async ({tools, review, c, attempt}) => {
  console.log('workload workers requests errors ops/s p50 p95 p99 (ms)');
  await bench('SQL', async i => {
    if (i%10 === 0) assert.equal((await tools(c,attempt)).points,0);
    else if (i%10 === 1) assert.ok(Array.isArray((await review({action:'cases'})).cases));
    else assert.equal((await tools(c,{action:'challenges'})).points,25);
  });
  Object.assign(process.env, {NODE_ENV:'test', DEMO:'1', DB_FILE:':memory:'});
  const server = require('../../studio/server');
  await new Promise(resolve => server.listen(0,'127.0.0.1',resolve));
  try {
    const url = 'http://127.0.0.1:'+server.address().port+'/api/catalog';
    await bench('Studio', async i => {
      const res = await fetch(url,{method:'POST', headers:{Authorization:'Bearer load'+(i%80)},body:'{}',signal:AbortSignal.timeout(5000)});
      const body = await res.json();
      assert.equal(res.status,200);
      assert.ok(body);
    });
  } finally { server.close(); }
};
