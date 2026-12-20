function test() {
    function check(ok,label) { if (!ok) throw Error(label) }
    function account(id,n) {
        const a = {id:()=>id,enabled:()=>true,name:()=>id}
        function box(name) {
            const data = []
            const messages = {
                id:()=>data.map(m=>m.id()),
                byId:i=>data.find(m=>m.id()===i),
                whose:q=>()=>data.filter(m=>m.messageId()===q.messageId)
            }
            return {name:()=>name,mailboxes:()=>[],account:()=>a,data,messages}
        }
        const root = box("Root"), spam = box("Spam"), inbox = box("Inbox")
        root.mailboxes = ()=>[spam]
        a.mailboxes = ()=>[root,inbox]
        for(let i=0;i<n;i++) spam.data.push({id:()=>i,messageId:()=>"mail"+i,
            exists:()=>true,readStatus:()=>!!(i%2),flaggedStatus:()=>!!(i%3),spam})
        a.spam = spam
        a.inbox = inbox
        return a
    }
    const a = account("A",27), b = account("B",1)
    const mail = {accounts:()=>[a,b],move:(m,d)=>{
        m.spam.data.splice(m.spam.data.indexOf(m),1)
        d.to.data.push(m)
    }}
    const routes = ["A","B"].map(id=>({id,source:["Root","Spam"],target:["Inbox"]}))
    check(perform(mail,{discover:true},1)[0].paths.length===3,"nested")
    let history = []
    function scan(time,preview) {
        const r = perform(mail,{routes,history,preview},time)
        history = r.history
        return r
    }
    check(scan(1,true).remaining===28 && !a.inbox.data.length,"preview")
    check(scan(2).moved===26 && b.inbox.data.length===1,"batch")
    check(scan(3).moved===2 && a.inbox.data.length===27,"second")
    check(scan(4).moved===0,"empty")
    b.spam.data.push(b.inbox.data.pop())
    check(scan(5).moved===1,"manual")
    b.spam.data.push(b.inbox.data.pop())
    check(scan(6).held===1,"loop")
    routes[1].target=["Missing"]
    check(scan(4000).errors===1,"missing")
    routes[1].target=routes[1].source
    check(scan(4001).errors===1,"same")
    routes[1].target=["Inbox"]
    check(scan(4002).moved===1,"retry")
    return "Recovery checks passed"
}
test()
