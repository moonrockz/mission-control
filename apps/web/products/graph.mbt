// Pure Mermaid flowchart generators and connection-table projections for the
// `Products` strip view (design UI-2).
//
// Uses deterministic synthetic node IDs (`p0`, `c0`, `sc0`, `ext0`) and
// sanitized labels so arbitrary product titles, protocols, or cyclic suite
// declarations always render cleanly to SVG via `@diagrams.render_fenced_diagram`.

///|
/// One flattened relationship row displayed in the accessible `Connections`
/// table alongside the Landscape or Product graph.
#derive(Eq, Debug)
pub(all) struct GraphConnectionRow {
  from_title : String
  relation : String
  protocol : String?
  to_title : String
  description : String?
}

///|
pub extend GraphConnectionRow with Eq::{equal, not_equal}

///|
pub extend GraphConnectionRow with @debug.Debug::{to_repr}

///|
/// Sanitizes arbitrary user-authored text into a safe single-line Mermaid
/// label that cannot break flowchart node, subgraph, or edge syntax.
pub fn sanitize_mermaid_label(
  raw : String,
  fallback~ : String = "Untitled",
) -> String {
  let buf = StringBuilder()
  let mut last_space = true
  for ch in raw {
    let mapped : Char = match ch {
      '\r' | '\n' | '\t' | ' ' => ' '
      '"' | '`' => '\''
      '\\' | '|' => '/'
      '[' | '{' => '('
      ']' | '}' => ')'
      '<' | '>' | '#' => ' '
      ';' => ','
      _ => ch
    }
    if mapped == ' ' {
      if !last_space {
        buf.write_char(' ')
        last_space = true
      }
    } else {
      buf.write_char(mapped)
      last_space = false
    }
  }
  let text = buf.to_string().trim().to_owned()
  if text.is_empty() {
    fallback
  } else {
    text
  }
}

///|
fn edge_label(relation : String, protocol : String?) -> String {
  let rel = sanitize_mermaid_label(relation, fallback="connects")
  match protocol {
    Some(proto) => {
      let clean_proto = sanitize_mermaid_label(proto, fallback="")
      if clean_proto.is_empty() {
        rel
      } else {
        "\{rel} (\{clean_proto})"
      }
    }
    None => rel
  }
}

///|
fn resource_key(bundle_label : String, document_path : String) -> String {
  "\{bundle_label}::\{document_path}"
}

///|
fn product_key(prod : @app.DeclaredProduct) -> String {
  resource_key(prod.bundle_label, prod.document_path)
}

///|
fn component_key(comp : @app.DeclaredComponent) -> String {
  resource_key(comp.bundle_label, comp.document_path)
}

///|
fn product_ref_key(r : @app.ProductRef) -> String {
  resource_key(r.bundle_label, r.document_path)
}

///|
fn connection_target_key(conn : @app.ResourceConnection) -> String? {
  if conn.target_bundle.is_empty() || conn.target_path.is_empty() {
    None
  } else {
    Some(resource_key(conn.target_bundle, conn.target_path))
  }
}

///|
fn node_label_with_meta(title : String, badge : String?) -> String {
  let clean = sanitize_mermaid_label(title)
  match badge {
    Some(b) => {
      let clean_b = sanitize_mermaid_label(b, fallback="")
      if clean_b.is_empty() {
        clean
      } else {
        "\{clean} (\{clean_b})"
      }
    }
    None => clean
  }
}

///|
/// Builds the workspace-wide `Landscape Graph` Mermaid flowchart showing
/// suites, member products, components, standalone components, and labeled
/// connections. Cycle-safe: cyclic suite relationships emit flat `includes`
/// edges rather than looping infinitely.
pub fn landscape_graph_mermaid(report : @app.ProductsReport) -> String {
  if report.products.is_empty() && report.standalone_components.is_empty() {
    return "flowchart LR\n  empty[\"No products declared\"]\n"
  }
  let lines : Array[String] = ["flowchart LR"]

  // Assign deterministic synthetic IDs to every product, owned component, and
  // standalone component in contract order.
  let prod_by_key : Map[String, @app.DeclaredProduct] = Map([])
  let prod_id : Map[String, String] = Map([])
  let comp_id : Map[String, String] = Map([])
  let mut p_seq = 0
  let mut c_seq = 0
  for prod in report.products {
    let pk = product_key(prod)
    prod_by_key[pk] = prod
    prod_id[pk] = "p\{p_seq}"
    p_seq += 1
    for comp in prod.components {
      let ck = component_key(comp)
      if !comp_id.contains(ck) {
        comp_id[ck] = "c\{c_seq}"
        c_seq += 1
      }
    }
  }
  let standalone_id : Map[String, String] = Map([])
  let mut sc_seq = 0
  for comp in report.standalone_components {
    let ck = component_key(comp)
    let id = "sc\{sc_seq}"
    standalone_id[ck] = id
    if !comp_id.contains(ck) {
      comp_id[ck] = id
    }
    sc_seq += 1
  }

  // Build parent -> children map for suite membership.
  let children_of : Map[String, Array[String]] = Map([])
  let has_parent : Map[String, Bool] = Map([])
  fn link_member(parent_k : String, child_k : String) {
    guard parent_k != child_k else { return }
    guard prod_by_key.contains(parent_k) && prod_by_key.contains(child_k) else {
      return
    }
    let list = match children_of.get(parent_k) {
      Some(existing) => existing
      None => {
        let fresh : Array[String] = []
        children_of[parent_k] = fresh
        fresh
      }
    }
    if !list.contains(child_k) {
      list.push(child_k)
    }
    has_parent[child_k] = true
  }
  for prod in report.products {
    let pk = product_key(prod)
    for member_ref in prod.member_products {
      link_member(pk, product_ref_key(member_ref))
    }
    if prod.suite is Some(suite_ref) {
      link_member(product_ref_key(suite_ref), pk)
    }
  }

  // Track which product keys are referenced directly by connections so we
  // guarantee a concrete node exists for them inside any subgraph.
  let product_needs_anchor : Map[String, Bool] = Map([])
  for prod in report.products {
    let pk = product_key(prod)
    if !prod.connections.is_empty() {
      product_needs_anchor[pk] = true
    }
    for conn in prod.connections {
      if connection_target_key(conn) is Some(tk) && prod_by_key.contains(tk) {
        product_needs_anchor[tk] = true
      }
    }
    for comp in prod.components {
      for conn in comp.connections {
        if connection_target_key(conn) is Some(tk) && prod_by_key.contains(tk) {
          product_needs_anchor[tk] = true
        }
      }
    }
  }
  for comp in report.standalone_components {
    for conn in comp.connections {
      if connection_target_key(conn) is Some(tk) && prod_by_key.contains(tk) {
        product_needs_anchor[tk] = true
      }
    }
  }

  let emitted : Map[String, Bool] = Map([])
  let in_stack : Map[String, Bool] = Map([])
  let cycle_edges : Array[(String, String)] = []

  fn emit_product(pk : String, indent : String) {
    guard prod_by_key.get(pk) is Some(prod) else { return }
    let pid = prod_id.get(pk).unwrap()
    emitted[pk] = true
    in_stack[pk] = true
    let members = children_of.get(pk).unwrap_or([])
    let has_nested = !members.is_empty() || !prod.components.is_empty()
    let title = node_label_with_meta(prod.title, prod.version)
    if has_nested {
      lines.push("\{indent}subgraph sg_\{pid}[\"\{title}\"]")
      let inner = indent + "  "
      if product_needs_anchor.contains(pk) ||
        (prod.components.is_empty() && members.is_empty()) {
        lines.push("\{inner}\{pid}[\"\{title}\"]")
      }
      for comp in prod.components {
        let cid = comp_id.get(component_key(comp)).unwrap()
        let clabel = node_label_with_meta(comp.title, comp.kind)
        lines.push("\{inner}\{cid}[\"\{clabel}\"]")
      }
      for child_k in members {
        if in_stack.contains(child_k) || emitted.contains(child_k) {
          // Cycle or shared membership: emit flat dashed edge after subgraphs.
          let child_id = prod_id.get(child_k).unwrap()
          product_needs_anchor[pk] = true
          product_needs_anchor[child_k] = true
          cycle_edges.push((pid, child_id))
        } else {
          emit_product(child_k, inner)
        }
      }
      lines.push("\{indent}end")
    } else {
      lines.push("\{indent}\{pid}[\"\{title}\"]")
    }
    in_stack.remove(pk)
  }

  // Emit roots first (products/suites with no parent suite).
  for prod in report.products {
    let pk = product_key(prod)
    if !has_parent.contains(pk) && !emitted.contains(pk) {
      emit_product(pk, "  ")
    }
  }
  // Emit any remaining products that only participated in a pure cycle.
  for prod in report.products {
    let pk = product_key(prod)
    if !emitted.contains(pk) {
      emit_product(pk, "  ")
    }
  }

  // Ensure every product referenced by a cycle edge has a concrete node.
  // (Nodes emitted inside subgraphs are already declared if they had
  // product_needs_anchor set; if discovered mid-cycle, declare outside.)
  let declared_nodes : Map[String, Bool] = Map([])
  for line in lines {
    let trimmed = line.trim().to_owned()
    if !trimmed.has_prefix("subgraph ") &&
      trimmed != "end" &&
      trimmed != "flowchart LR" {
      if trimmed.find("[") is Some(idx) {
        declared_nodes[trimmed[:idx].to_owned()] = true
      }
    }
  }
  for prod in report.products {
    let pk = product_key(prod)
    let pid = prod_id.get(pk).unwrap()
    if product_needs_anchor.contains(pk) && !declared_nodes.contains(pid) {
      let title = node_label_with_meta(prod.title, prod.version)
      lines.push("  \{pid}[\"\{title}\"]")
      declared_nodes[pid] = true
    }
  }

  // Emit standalone components.
  if !report.standalone_components.is_empty() {
    lines.push("  subgraph sg_standalone[\"Standalone Components\"]")
    for comp in report.standalone_components {
      let ck = component_key(comp)
      let sid = standalone_id.get(ck).unwrap()
      let clabel = node_label_with_meta(comp.title, comp.kind)
      lines.push("    \{sid}[\"\{clabel}\"]")
      declared_nodes[sid] = true
    }
    lines.push("  end")
  }

  // Emit cycle/diamond `includes` edges.
  for pair in cycle_edges {
    lines.push("  \{pair.0} -.->|\"includes\"| \{pair.1}")
  }

  // Emit all labeled connections across products, components, and standalone components.
  let ext_id : Map[String, String] = Map([])
  let mut ext_seq = 0
  fn resolve_target_node(conn : @app.ResourceConnection) -> String {
    match connection_target_key(conn) {
      Some(tk) =>
        match comp_id.get(tk) {
          Some(id) => id
          None =>
            match prod_id.get(tk) {
              Some(id) => id
              None => {
                let ext_key = "k:\{tk}"
                match ext_id.get(ext_key) {
                  Some(id) => id
                  None => {
                    let id = "ext\{ext_seq}"
                    ext_seq += 1
                    ext_id[ext_key] = id
                    let lbl = sanitize_mermaid_label(conn.target_title)
                    lines.push("  \{id}[\"\{lbl}\"]")
                    id
                  }
                }
              }
            }
        }
      None => {
        let lbl = sanitize_mermaid_label(conn.target_title)
        let ext_key = "t:\{lbl}"
        match ext_id.get(ext_key) {
          Some(id) => id
          None => {
            let id = "ext\{ext_seq}"
            ext_seq += 1
            ext_id[ext_key] = id
            lines.push("  \{id}[\"\{lbl}\"]")
            id
          }
        }
      }
    }
  }

  for prod in report.products {
    let pid = prod_id.get(product_key(prod)).unwrap()
    for conn in prod.connections {
      let tid = resolve_target_node(conn)
      let lbl = edge_label(conn.relation, conn.protocol)
      lines.push("  \{pid} -->|\"\{lbl}\"| \{tid}")
    }
    for comp in prod.components {
      let cid = comp_id.get(component_key(comp)).unwrap()
      for conn in comp.connections {
        let tid = resolve_target_node(conn)
        let lbl = edge_label(conn.relation, conn.protocol)
        lines.push("  \{cid} -->|\"\{lbl}\"| \{tid}")
      }
    }
  }
  for comp in report.standalone_components {
    let sid = standalone_id.get(component_key(comp)).unwrap()
    for conn in comp.connections {
      let tid = resolve_target_node(conn)
      let lbl = edge_label(conn.relation, conn.protocol)
      lines.push("  \{sid} -->|\"\{lbl}\"| \{tid}")
    }
  }

  lines.join("\n") + "\n"
}

///|
/// Builds the focused Mermaid interaction flowchart for one selected declared
/// product or product suite, grouping its components (or member products)
/// inside its boundary and showing external connected targets outside.
pub fn product_graph_mermaid(
  report : @app.ProductsReport,
  product : @app.DeclaredProduct,
) -> String {
  let lines : Array[String] = ["flowchart LR"]
  let focus_title = node_label_with_meta(product.title, product.version)
  let focus_pk = product_key(product)

  let internal_id : Map[String, String] = Map([])
  let mut c_seq = 0

  lines.push("  subgraph sg_focus[\"\{focus_title}\"]")
  let has_members = product.kind == Suite && !product.member_products.is_empty()
  let has_components = !product.components.is_empty()
  let has_incoming_to_focus : Bool = {
    let mut found = false
    for other in report.products {
      for conn in other.connections {
        if connection_target_key(conn) == Some(focus_pk) {
          found = true
          break
        }
      }
      if found {
        break
      }
      for comp in other.components {
        for conn in comp.connections {
          if connection_target_key(conn) == Some(focus_pk) {
            found = true
            break
          }
        }
        if found {
          break
        }
      }
      if found {
        break
      }
    }
    if !found {
      for comp in report.standalone_components {
        for conn in comp.connections {
          if connection_target_key(conn) == Some(focus_pk) {
            found = true
            break
          }
        }
        if found {
          break
        }
      }
    }
    found
  }
  if !has_components && !has_members {
    internal_id[focus_pk] = "focus"
    lines.push("    focus[\"\{focus_title}\"]")
  } else {
    if !product.connections.is_empty() || has_incoming_to_focus {
      internal_id[focus_pk] = "focus"
      lines.push("    focus[\"\{focus_title}\"]")
    }
    for comp in product.components {
      let ck = component_key(comp)
      let id = "c\{c_seq}"
      c_seq += 1
      internal_id[ck] = id
      let lbl = node_label_with_meta(comp.title, comp.kind)
      lines.push("    \{id}[\"\{lbl}\"]")
    }
    if has_members {
      for mref in product.member_products {
        let mk = product_ref_key(mref)
        if !internal_id.contains(mk) {
          let id = "m\{c_seq}"
          c_seq += 1
          internal_id[mk] = id
          let lbl = sanitize_mermaid_label(mref.title)
          lines.push("    \{id}[\"\{lbl}\"]")
        }
      }
    }
  }
  lines.push("  end")

  let ext_id : Map[String, String] = Map([])
  let mut ext_seq = 0
  fn external_node(key : String, title : String) -> String {
    match ext_id.get(key) {
      Some(id) => id
      None => {
        let id = "ext\{ext_seq}"
        ext_seq += 1
        ext_id[key] = id
        let lbl = sanitize_mermaid_label(title)
        lines.push("  \{id}[\"\{lbl}\"]")
        id
      }
    }
  }

  fn resolve_target(conn : @app.ResourceConnection) -> String {
    match connection_target_key(conn) {
      Some(tk) =>
        match internal_id.get(tk) {
          Some(id) => id
          None => external_node("k:\{tk}", conn.target_title)
        }
      None => {
        let lbl = sanitize_mermaid_label(conn.target_title)
        external_node("t:\{lbl}", lbl)
      }
    }
  }

  // Outgoing connections from the product itself.
  if internal_id.get(focus_pk) is Some(fid) {
    for conn in product.connections {
      let tid = resolve_target(conn)
      let lbl = edge_label(conn.relation, conn.protocol)
      lines.push("  \{fid} -->|\"\{lbl}\"| \{tid}")
    }
  }
  // Outgoing connections from each owned component.
  for comp in product.components {
    let cid = internal_id.get(component_key(comp)).unwrap()
    for conn in comp.connections {
      let tid = resolve_target(conn)
      let lbl = edge_label(conn.relation, conn.protocol)
      lines.push("  \{cid} -->|\"\{lbl}\"| \{tid}")
    }
  }
  // Outgoing connections from member products (when viewing a suite).
  if has_members {
    for other in report.products {
      let ok = product_key(other)
      if ok == focus_pk {
        continue
      }
      if internal_id.get(ok) is Some(mid) {
        for conn in other.connections {
          let tid = resolve_target(conn)
          let lbl = edge_label(conn.relation, conn.protocol)
          lines.push("  \{mid} -->|\"\{lbl}\"| \{tid}")
        }
      }
    }
  }

  // Incoming connections from external products or components in the workspace.
  for other in report.products {
    let ok = product_key(other)
    if ok != focus_pk && !internal_id.contains(ok) {
      for conn in other.connections {
        if connection_target_key(conn) is Some(tk) &&
          internal_id.get(tk) is Some(tid) {
          let sid = external_node("k:\{ok}", other.title)
          let lbl = edge_label(conn.relation, conn.protocol)
          lines.push("  \{sid} -->|\"\{lbl}\"| \{tid}")
        }
      }
    }
    for comp in other.components {
      let ck = component_key(comp)
      if !internal_id.contains(ck) {
        for conn in comp.connections {
          if connection_target_key(conn) is Some(tk) &&
            internal_id.get(tk) is Some(tid) {
            let sid = external_node("k:\{ck}", comp.title)
            let lbl = edge_label(conn.relation, conn.protocol)
            lines.push("  \{sid} -->|\"\{lbl}\"| \{tid}")
          }
        }
      }
    }
  }
  for comp in report.standalone_components {
    let ck = component_key(comp)
    if !internal_id.contains(ck) {
      for conn in comp.connections {
        if connection_target_key(conn) is Some(tk) &&
          internal_id.get(tk) is Some(tid) {
          let sid = external_node("k:\{ck}", comp.title)
          let lbl = edge_label(conn.relation, conn.protocol)
          lines.push("  \{sid} -->|\"\{lbl}\"| \{tid}")
        }
      }
    }
  }

  lines.join("\n") + "\n"
}

///|
/// Builds the focused Mermaid interaction flowchart for one standalone
/// component and its outgoing/incoming connections.
pub fn component_graph_mermaid(
  report : @app.ProductsReport,
  component : @app.DeclaredComponent,
) -> String {
  let lines : Array[String] = ["flowchart LR"]
  let focus_ck = component_key(component)
  let focus_label = node_label_with_meta(component.title, component.kind)
  lines.push("  subgraph sg_focus[\"\{focus_label}\"]")
  lines.push("    focus[\"\{focus_label}\"]")
  lines.push("  end")

  let ext_id : Map[String, String] = Map([])
  let mut ext_seq = 0
  fn external_node(key : String, title : String) -> String {
    match ext_id.get(key) {
      Some(id) => id
      None => {
        let id = "ext\{ext_seq}"
        ext_seq += 1
        ext_id[key] = id
        let lbl = sanitize_mermaid_label(title)
        lines.push("  \{id}[\"\{lbl}\"]")
        id
      }
    }
  }

  for conn in component.connections {
    let tid = match connection_target_key(conn) {
      Some(tk) if tk == focus_ck => "focus"
      Some(tk) => external_node("k:\{tk}", conn.target_title)
      None => {
        let lbl = sanitize_mermaid_label(conn.target_title)
        external_node("t:\{lbl}", lbl)
      }
    }
    let lbl = edge_label(conn.relation, conn.protocol)
    lines.push("  focus -->|\"\{lbl}\"| \{tid}")
  }

  for prod in report.products {
    let pk = product_key(prod)
    for conn in prod.connections {
      if connection_target_key(conn) == Some(focus_ck) {
        let sid = external_node("k:\{pk}", prod.title)
        let lbl = edge_label(conn.relation, conn.protocol)
        lines.push("  \{sid} -->|\"\{lbl}\"| focus")
      }
    }
    for comp in prod.components {
      let ck = component_key(comp)
      for conn in comp.connections {
        if connection_target_key(conn) == Some(focus_ck) {
          let sid = external_node("k:\{ck}", comp.title)
          let lbl = edge_label(conn.relation, conn.protocol)
          lines.push("  \{sid} -->|\"\{lbl}\"| focus")
        }
      }
    }
  }
  for comp in report.standalone_components {
    let ck = component_key(comp)
    if ck == focus_ck {
      continue
    }
    for conn in comp.connections {
      if connection_target_key(conn) == Some(focus_ck) {
        let sid = external_node("k:\{ck}", comp.title)
        let lbl = edge_label(conn.relation, conn.protocol)
        lines.push("  \{sid} -->|\"\{lbl}\"| focus")
      }
    }
  }

  lines.join("\n") + "\n"
}

///|
/// Flattens every connection across a workspace report for the accessible
/// `Connections` table in the Landscape Graph view.
pub fn landscape_connections(
  report : @app.ProductsReport,
) -> ReadOnlyArray[GraphConnectionRow] {
  let rows : Array[GraphConnectionRow] = []
  for prod in report.products {
    for conn in prod.connections {
      rows.push({
        from_title: prod.title,
        relation: conn.relation,
        protocol: conn.protocol,
        to_title: conn.target_title,
        description: conn.description,
      })
    }
    for comp in prod.components {
      for conn in comp.connections {
        rows.push({
          from_title: "\{prod.title} / \{comp.title}",
          relation: conn.relation,
          protocol: conn.protocol,
          to_title: conn.target_title,
          description: conn.description,
        })
      }
    }
  }
  for comp in report.standalone_components {
    for conn in comp.connections {
      rows.push({
        from_title: comp.title,
        relation: conn.relation,
        protocol: conn.protocol,
        to_title: conn.target_title,
        description: conn.description,
      })
    }
  }
  ReadOnlyArray::from_array(rows)
}

///|
/// Flattens all outgoing and incoming connections touching `product` or its
/// components for the accessible `Connections` table in the Product view.
pub fn product_connections(
  report : @app.ProductsReport,
  product : @app.DeclaredProduct,
) -> ReadOnlyArray[GraphConnectionRow] {
  let rows : Array[GraphConnectionRow] = []
  let focus_pk = product_key(product)
  let internal_keys : Map[String, Bool] = Map([(focus_pk, true)])
  for comp in product.components {
    internal_keys[component_key(comp)] = true
  }
  if product.kind == Suite {
    for mref in product.member_products {
      internal_keys[product_ref_key(mref)] = true
    }
  }
  for conn in product.connections {
    rows.push({
      from_title: product.title,
      relation: conn.relation,
      protocol: conn.protocol,
      to_title: conn.target_title,
      description: conn.description,
    })
  }
  for comp in product.components {
    for conn in comp.connections {
      rows.push({
        from_title: comp.title,
        relation: conn.relation,
        protocol: conn.protocol,
        to_title: conn.target_title,
        description: conn.description,
      })
    }
  }
  for other in report.products {
    let ok = product_key(other)
    if ok != focus_pk {
      let is_suite_member = internal_keys.contains(ok)
      for conn in other.connections {
        let targets_internal = match connection_target_key(conn) {
          Some(tk) => internal_keys.contains(tk)
          None => false
        }
        if is_suite_member || targets_internal {
          rows.push({
            from_title: other.title,
            relation: conn.relation,
            protocol: conn.protocol,
            to_title: conn.target_title,
            description: conn.description,
          })
        }
      }
    }
    for comp in other.components {
      let ck = component_key(comp)
      if !internal_keys.contains(ck) {
        for conn in comp.connections {
          if connection_target_key(conn) is Some(tk) &&
            internal_keys.contains(tk) {
            rows.push({
              from_title: "\{other.title} / \{comp.title}",
              relation: conn.relation,
              protocol: conn.protocol,
              to_title: conn.target_title,
              description: conn.description,
            })
          }
        }
      }
    }
  }
  for comp in report.standalone_components {
    for conn in comp.connections {
      if connection_target_key(conn) is Some(tk) && internal_keys.contains(tk) {
        rows.push({
          from_title: comp.title,
          relation: conn.relation,
          protocol: conn.protocol,
          to_title: conn.target_title,
          description: conn.description,
        })
      }
    }
  }
  ReadOnlyArray::from_array(rows)
}

///|
/// Flattens all outgoing and incoming connections touching one standalone
/// component for the accessible `Connections` table.
pub fn component_connections(
  report : @app.ProductsReport,
  component : @app.DeclaredComponent,
) -> ReadOnlyArray[GraphConnectionRow] {
  let rows : Array[GraphConnectionRow] = []
  let focus_ck = component_key(component)
  for conn in component.connections {
    rows.push({
      from_title: component.title,
      relation: conn.relation,
      protocol: conn.protocol,
      to_title: conn.target_title,
      description: conn.description,
    })
  }
  for prod in report.products {
    for conn in prod.connections {
      if connection_target_key(conn) == Some(focus_ck) {
        rows.push({
          from_title: prod.title,
          relation: conn.relation,
          protocol: conn.protocol,
          to_title: conn.target_title,
          description: conn.description,
        })
      }
    }
    for comp in prod.components {
      for conn in comp.connections {
        if connection_target_key(conn) == Some(focus_ck) {
          rows.push({
            from_title: "\{prod.title} / \{comp.title}",
            relation: conn.relation,
            protocol: conn.protocol,
            to_title: conn.target_title,
            description: conn.description,
          })
        }
      }
    }
  }
  for comp in report.standalone_components {
    if component_key(comp) == focus_ck {
      continue
    }
    for conn in comp.connections {
      if connection_target_key(conn) == Some(focus_ck) {
        rows.push({
          from_title: comp.title,
          relation: conn.relation,
          protocol: conn.protocol,
          to_title: conn.target_title,
          description: conn.description,
        })
      }
    }
  }
  ReadOnlyArray::from_array(rows)
}
