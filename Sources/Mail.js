// Invoked by osascript with a JSON literal supplied via stdin.
function perform(mail, request, now) {
    function accounts() { return mail.accounts().filter(a => a.enabled()) }
    function unique(items) {
        if (items.length !== 1) throw Error("Ambiguous or missing mailbox")
        return items[0]
    }
    function paths(parent, prefix) {
        if (prefix.length > 32) throw Error("Folder depth")
        const result = []
        for (const box of parent.mailboxes()) {
            const path = prefix.concat(box.name())
            result.push(path, ...paths(box, path))
        }
        return result
    }
    if (request.discover) {
        return accounts().map(a => ({id:a.id(), name:a.name(), paths:paths(a, [])}))
    }
    const history = request.history.filter(h => now - h.time < 3600)
    const result = {history, moved:0, held:0, errors:0, remaining:0}
    for (const route of request.routes) {
        try {
            const account = unique(accounts().filter(a => a.id() === route.id))
            function resolve(path) {
                if (!path.length) throw Error("Empty path")
                const box = path.reduce((parent, name) =>
                    unique(parent.mailboxes().filter(b => b.name() === name)), account)
                if (box.account().id() !== route.id) throw Error("Wrong account")
                return box
            }
            if (JSON.stringify(route.source) === JSON.stringify(route.target)) throw Error("Same folder")
            const from = resolve(route.source), to = resolve(route.target)
            const ids = from.messages.id()
            result.remaining += ids.length
            if (request.preview) continue
            let attempts = 0
            for (const id of ids) {
                if (attempts >= 25) break
                try {
                    const msg = from.messages.byId(id)
                    if (!msg.exists() || msg.id() !== id) continue
                    const header = msg.messageId()
                    const key = JSON.stringify([route.id,header || id])
                    if (history.filter(h => h.key === key).length >= 2) {
                        result.held++
                        continue
                    }
                    attempts++
                    const read = msg.readStatus(), flag = msg.flaggedStatus()
                    if (!from.messages.id().includes(id)) continue
                    history.push({key,time:now})
                    mail.move(msg, {to})
                    const found = header ? to.messages.whose({messageId:header})() :
                        [to.messages.byId(id)].filter(m => m.exists())
                    if (from.messages.id().includes(id) || found.length !== 1 ||
                        found[0].readStatus() !== read || found[0].flaggedStatus() !== flag) {
                        result.errors++
                    } else {
                        result.moved++
                        result.remaining--
                    }
                } catch (e) {
                    if (e.errorNumber === -1743) throw e
                    result.errors++
                    if (result.errors >= 5) break
                }
            }
        } catch (e) {
            if (e.errorNumber === -1743) throw e
            result.errors++
        }
    }
    result.history = history.slice(-5000)
    return result
}
