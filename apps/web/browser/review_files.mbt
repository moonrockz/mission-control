///|
/// The host keeps the original link in the DOM. Save the scroll containers
/// before opening the attachment, while the document still has its full height.
extern "js" fn sync_review_position() -> Unit =
  #| () => {
  #|   if (typeof document === "undefined") return;
  #|   const origin = document.getElementById("mc-review-origin");
  #|   if (!origin) return;
  #|   if (!origin.mcBound) {
  #|     origin.mcBound = true;
  #|     origin.addEventListener("click", event => {
  #|       const link = event.target.closest("button.mc-md-link-btn");
  #|       if (!link) return;
  #|       const positions = [];
  #|       for (let el = link; el; el = el.parentElement)
  #|         positions.push([el, el.scrollTop, el.scrollLeft]);
  #|       origin.mcReturn = {link, positions};
  #|     }, true);
  #|   }
  #|   const back = document.getElementById("mc-example-back");
  #|   if (back && !origin.mcOpen) {
  #|     origin.mcOpen = true;
  #|     back.focus();
  #|     back.scrollIntoView({block:"nearest"});
  #|   } else if (!back && origin.mcOpen) {
  #|     origin.mcOpen = false;
  #|     const saved = origin.mcReturn;
  #|     origin.mcReturn = null;
  #|     if (!saved || !saved.link.isConnected) return;
  #|     saved.link.focus({preventScroll:true});
  #|     for (const [el,y,x] of saved.positions) { el.scrollTop = y; el.scrollLeft = x; }
  #|   }
  #| }

///|
/// Parse into inert template content. Construct a separate static document
/// from display elements and local images. Never attach input nodes to the
/// application document. The frame has no origin, scripts or forms.
extern "js" fn mount_review_example(
  path : String,
  snapshot : String,
  attempt : Int32,
  source : () -> String,
  manifest : () -> String,
  report : (String) -> Unit,
) -> Unit =
  #| (path,snapshot,attempt,source,manifest,report) => {
  #|   if (typeof document === "undefined") return;
  #|   const mount = document.getElementById("mc-example-frame");
  #|   if (!mount) return;
  #|   const host = mount.firstElementChild || mount.appendChild(document.createElement("div"));
  #|   if (host.mcSnapshot === snapshot && host.mcPath === path && host.mcAttempt === attempt) return;
  #|   host.mcDispose?.();
  #|   host.mcAttempt = attempt;
  #|   host.mcSnapshot = snapshot;
  #|   host.mcPath = path;
  #|   host.replaceChildren();
  #|   try {
  #|     const {files,links} = JSON.parse(manifest());
  #|     const byPath = new Map(files.map(f => [f.path,f]));
  #|     const read = f => new TextDecoder().decode(Uint8Array.from(atob(f.content), c=>c.charCodeAt(0)));
  #|     const get = (from,dest) => byPath.get(links.find(l=>l.from_path === from && l.destination === dest)?.target);
  #|     const uri = f => f?.media_type?.startsWith("image/") && f.content ? "data:"+f.media_type+";base64,"+f.content : "";
  #|     const inert = document.implementation.createHTMLDocument("");
  #|     const template = inert.createElement("template");
  #|     template.innerHTML = byPath.has(path) ? read(byPath.get(path)) : source();
  #|     const allowed = new Set(("main article section aside header footer nav div span h1 h2 h3 h4 h5 h6 p a img " +
  #|       "strong b i em del s u small mark abbr time sub sup br hr code pre kbd samp var blockquote q cite " +
  #|       "ul ol li dl dt dd table caption colgroup col thead tbody tfoot tr th td figure figcaption details summary " +
  #|       "svg g title desc rect circle ellipse line path polygon polyline text tspan defs marker clipPath linearGradient radialGradient stop").split(" "));
  #|     const attrs = new Set(("id class style lang dir title role alt open width height colspan rowspan scope start " +
  #|       "viewBox preserveAspectRatio fill stroke stroke-width stroke-linecap stroke-linejoin stroke-dasharray d x y " +
  #|       "x1 x2 y1 y2 dx dy cx cy r rx ry points transform text-anchor font-size font-family font-weight opacity " +
  #|       "marker-end marker-start refX refY markerWidth markerHeight orient offset stop-color clip-path").split(" "));
  #|     let budget = 8 * 1024 * 1024;
  #|     const bounded = s => {
  #|       budget -= s.length;
  #|       if (budget < 0) throw new Error("Preview is too large");
  #|       return s;
  #|     };
  #|     // Match a whole import before considering an ordinary image URL.
  #|     const cssUrl = /url\(\s*("[^"]*"|'[^']*'|[^\s"')]+)\s*\)/.source;
  #|     const cssLinks = new RegExp(String.raw`@import\s+(?:${cssUrl}|("[^"]*"|'[^']*'))\s*;|${cssUrl}`, "gi");
  #|     const css = (text,from,depth=0) => {
  #|       if (depth>8 || /<\//.test(text)) return "";
  #|       bounded(text);
  #|       return text.replace(cssLinks, (match,importUrl,quoted,img)=>{
  #|         const ref = importUrl || quoted || img;
  #|         const dest = /^["']/.test(ref) ? ref.slice(1,-1) : ref;
  #|         const file = get(from,dest);
  #|         if (!img) return file?.media_type==="text/css" ? css(read(file),file.path,depth+1) : "";
  #|         if (dest.startsWith("#")) return match;
  #|         return 'url("'+bounded(uri(file))+'")';
  #|       });
  #|     };
  #|     const output = inert.createElement("div");
  #|     if (attempt) {
  #|       for (const name of ["button","select","option","label"]) allowed.add(name);
  #|       for (const attr of ["value","selected","disabled"]) attrs.add(attr);
  #|     }
  #|     function copy(node,parent,depth) {
  #|       if (depth>128) throw new Error("Too deeply nested");
  #|       if (node.nodeType===3) { parent.append(node.data); return; }
  #|       if (node.nodeType!==1) return;
  #|       const name = node.localName;
  #|       if (name==="style" || name==="link") {
  #|         const sheet = name==="link" ? get(path,node.getAttribute("href")) : null;
  #|         if (name==="link" && sheet?.media_type!=="text/css") return;
  #|         const style = inert.createElement("style");
  #|         style.textContent = sheet ? css(read(sheet),sheet.path) : css(node.textContent,path);
  #|         parent.append(style);
  #|         return;
  #|       }
  #|       if (!allowed.has(name)) return;
  #|       const out = node.namespaceURI==="http://www.w3.org/2000/svg"
  #|         ? inert.createElementNS(node.namespaceURI,name) : inert.createElement(name);
  #|       for (const attr of node.attributes) {
  #|         if (attempt && (attr.name==="onclick" || attr.name==="onchange"))
  #|           out.setAttribute("data-"+attr.name,attr.value);
  #|         if (attrs.has(attr.name) || attr.name.startsWith("aria-"))
  #|           out.setAttribute(attr.name,attr.name==="style" ? css(attr.value,path) : attr.value);
  #|       }
  #|       if (name==="a") {
  #|         const href = node.getAttribute("href");
  #|         if (href?.startsWith("#")) out.setAttribute("href","about:srcdoc"+href);
  #|       }
  #|       if (name==="img") {
  #|         const ref = node.getAttribute("src") || "";
  #|         const src = /^data:image\/(?:png|jpeg|gif|webp);base64,[a-zA-Z0-9+/]+=*$/.test(ref)
  #|           ? ref : uri(get(path,ref));
  #|         if (src) out.setAttribute("src",bounded(src));
  #|         else {parent.append(node.getAttribute("alt") ?? "Image unavailable");return;}
  #|       }
  #|       for (const child of node.childNodes) copy(child,out,depth+1);
  #|       parent.append(out);
  #|     }
  #|     for (const child of template.content.childNodes) copy(child,output,0);
  #|     if (attempt) {
  #|       const scripts = Array.from(template.content.querySelectorAll("script"), el=>{
  #|         if (!el.hasAttribute("src")) return bounded(el.textContent);
  #|         const script = get(path,el.getAttribute("src"));
  #|         if (script?.media_type!=="text/javascript") throw new Error("Missing script");
  #|         return bounded(read(script));
  #|       });
  #|       if (!scripts.length) throw new Error("No scripts");
  #|       const redraw = markup => {
  #|         if (typeof markup!=="string" || markup.length>1048576) throw new Error("Invalid render");
  #|         budget = 8*1024*1024;
  #|         const next = inert.createElement("template");
  #|         next.innerHTML = markup;
  #|         const clean = inert.createElement("div");
  #|         for (const node of next.content.childNodes) copy(node,clean,0);
  #|         return clean.innerHTML;
  #|       };
  #|       runExample(host,path,scripts,output.innerHTML,redraw,report);
  #|       return;
  #|     }
  #|     const visible = output.cloneNode(true);
  #|     visible.querySelectorAll("style,title").forEach(el=>el.remove());
  #|     if (!visible.textContent.trim() && !visible.querySelector("svg,img")) {
  #|       host.textContent = "This page has no static content. Read its source or check the available captures.";
  #|       return;
  #|     }
  #|     const frame = document.createElement("iframe");
  #|     if (!("sandbox" in frame && "srcdoc" in frame)) throw new Error("Unsupported host");
  #|     frame.title = "Static preview of "+path;
  #|     frame.setAttribute("sandbox","");
  #|     frame.referrerPolicy = "no-referrer";
  #|     frame.srcdoc = '<!doctype html><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" '+
  #|       'content="default-src \'none\'; base-uri \'none\'; form-action \'none\'; img-src data:; style-src \'unsafe-inline\'">'+
  #|       '<style>body{overflow-wrap:anywhere}img,svg{max-width:100%}</style><body>'+output.innerHTML;
  #|     host.append(frame);
  #|   } catch {
  #|     if (attempt) report("This example needs features unavailable here. Static preview is still available.");
  #|     host.textContent = "Preview unavailable. Read the source or return to the document.";
  #|   }
  #|   function runExample(host,path,scripts,initial,redraw,report) {
  #|     const frame = document.createElement("iframe");
  #|     if (!("sandbox" in frame && "srcdoc" in frame && window.Worker && window.MessageChannel && window.isSecureContext))
  #|       throw new Error("Unsupported host");
  #|     const shim = [
  #|       'const root={set innerHTML(html){self.postMessage(String(html))},scrollIntoView(){}};',
  #|       'const document={body:root,getElementById:()=>root,querySelector:()=>root,addEventListener(){}};',
  #|       'const matchMedia=()=>({matches:false});',
  #|       'self.onmessage=ev=>{',
  #|       'const call=/^([A-Za-z_$][\\w$]*)\\(([^()]*)\\)$/.exec(ev.data.action);',
  #|       'if(!call || !Object.hasOwn(self,call[1]) || typeof self[call[1]]!=="function")return;',
  #|       'const arg=call[2];',
  #|       'if(!arg) self[call[1]]();',
  #|       'else if(arg==="this.value") self[call[1]](ev.data.value);',
  #|       'else if(/^-?\\d+$/.test(arg)) self[call[1]](Number(arg));',
  #|       'else if(/^["\\x27][^"\\x27]*["\\x27]$/.test(arg)) self[call[1]](arg.slice(1,-1));',
  #|       '};'
  #|     ].join("\n");
  #|     frame.title = "Interactive preview of "+path;
  #|     frame.setAttribute("sandbox","allow-scripts");
  #|     frame.referrerPolicy = "no-referrer";
  #|     frame.src = "/review-frame";
  #|     const channel = new MessageChannel();
  #|     let ready = false, disposed = false;
  #|     const dispose = () => {
  #|       disposed = true;
  #|       clearTimeout(timer);
  #|       observer.disconnect();
  #|       channel.port1.close();
  #|       frame.remove();
  #|     };
  #|     const fail = () => {
  #|       if (!disposed) { dispose(); report("The example stopped. You can try again or use the static preview."); }
  #|     };
  #|     const timer = setTimeout(fail,5000);
  #|     const observer = new MutationObserver(()=>{if (!frame.isConnected) dispose()});
  #|     observer.observe(document.body,{childList:true,subtree:true});
  #|     host.mcDispose = dispose;
  #|     channel.port1.onmessage = ev => {
  #|       if (disposed || !frame.isConnected) return;
  #|       if (ev.data === true) {
  #|         if (!ready) { ready=true; clearTimeout(timer); report(""); }
  #|         return;
  #|       }
  #|       try { channel.port1.postMessage(redraw(ev.data)); } catch { fail(); }
  #|     };
  #|     frame.onload = () => {
  #|       if (!disposed) frame.contentWindow.postMessage({initial,program:shim+"\n"+scripts.join("\n;\n")},"*",[channel.port2]);
  #|       frame.onload = null;
  #|     };
  #|     host.append(frame);
  #|   }
  #| }

///|
extern "js" fn schedule_access_check(
  generation : Int32,
  waiting : Bool,
  notify : () -> Unit,
) -> Unit =
  #| (generation,waiting,notify) => {
  #|   if (typeof document==="undefined") return;
  #|   const host = document.getElementById("mc-example-frame");
  #|   if (!host) return;
  #|   const key = generation+":"+waiting;
  #|   if (host.mcCheckKey===key) return;
  #|   clearTimeout(host.mcAccessTimer);
  #|   host.mcCheckKey=key;
  #|   if (generation) host.mcAccessTimer=setTimeout(()=>{
  #|     if (host.isConnected && host.mcCheckKey===key) notify();
  #|   },waiting ? 5000 : 3000);
  #| }

///|
/// After render, restore the invoking link or mount the selected example
/// and arrange the next access check for the current attempt.
pub fn sync_review_files_cmd(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @cmd.Cmd {
  guard model.review_files.load is Available(files) &&
    model.active_live_intent() is Some(intent) &&
    model.open_review_document(intent) is Some(doc) else {
    return @cmd.none
  }
  let path = match model.review_files.attachment {
    Some(page) => page.file.path
    None => doc.path
  }
  let generation = match model.review_files.interaction {
    Starting(id) | Interactive(id) => id
    _ => 0
  }
  @cmd.custom_cmd(
    scheduler => {
      sync_review_position()
      let access = match model.review_files.interaction {
        Interactive(id) | Checking(id) => id
        _ => 0
      }
      let waiting = model.review_files.checking_access
      schedule_access_check(access, waiting, () => {
        scheduler.add(
          emit(
            if waiting {
              ReviewAccessExpired(access)
            } else {
              RecheckReviewInteraction(access)
            },
          ),
        )
      })
      mount_review_example(
        path,
        files.snapshot,
        generation,
        () => doc.source_lines.iter().join("\n"),
        () => @json.to_json(files).stringify(),
        reason => {
          scheduler.add(
            emit(
              ReviewInteractionReply(
                generation,
                if reason.is_empty() {
                  Ok(())
                } else {
                  Err(reason)
                },
              ),
            ),
          )
        },
      )
    },
    kind=@cmd.after_render,
  )
}
