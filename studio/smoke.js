Object.assign(process.env,{NODE_ENV:'test',DEMO:'1',DB_FILE:':memory:'})
require('./seed')
const {chromium}=require('playwright-core')
const server=require('./server')
server.listen(0,'127.0.0.1',async()=>{
 let browser
 try{
 browser=await chromium.launch({...(process.env.CHROME_BIN ? {executablePath:process.env.CHROME_BIN} : {channel:'chrome'}),args:['--use-fake-device-for-media-stream','--use-fake-ui-for-media-stream']})
 const page=await browser.newPage()
 page.setDefaultTimeout(5000)
 page.on('pageerror',e=>console.error(e.message))
 await page.goto('http://127.0.0.1:'+server.address().port+'/studio/')
 const click=name=>page.getByRole('button',{name}).click()
 await click('Demo login · learner')
 await click('Practice exchange')
 await page.getByText(/media simulated/).waitFor()
 await click('Leave')
 await click(/prepaid/)
 await click('Simulate capture')
 await click('Learning path')
 await page.getByPlaceholder('Cloud engineer').fill('Platform engineer')
 await click('Generate plan')
 await page.getByText('WEEK 4').waitFor()
 console.log('Demo login, exchange, checkout and path passed')
 }catch(e){console.error(e.message);process.exitCode=1}
 finally{await browser?.close();server.close()}
})
