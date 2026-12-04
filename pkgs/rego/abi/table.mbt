///|
/// The values that the host can see, by the address of their cell. The
/// addresses go up from the start to the end of the arrays.
priv struct ValueTable {
  addresses : Array[Address]
  values : Array[@value.Value]
}

///|
fn ValueTable::ValueTable() -> ValueTable {
  { addresses: [], values: [], }
}

///|
/// The index of the first cell at the address or after it.
fn ValueTable::lower_bound(self : ValueTable, address : Address) -> Int32 {
  let mut low = 0
  let mut high = self.addresses.length()
  while low < high {
    let middle = (low + high) / 2
    if self.addresses[middle] < address {
      low = middle + 1
    } else {
      high = middle
    }
  }
  low
}

///|
fn ValueTable::index_of(self : ValueTable, address : Address) -> Int32? {
  let index = self.lower_bound(address)
  if index < self.addresses.length() && self.addresses[index] == address {
    Some(index)
  } else {
    None
  }
}

///|
fn ValueTable::get(self : ValueTable, address : Address) -> @value.Value? {
  self.index_of(address).map(index => self.values[index])
}

///|
/// Puts the value at the address. Values usually come in the order of their
/// addresses.
fn ValueTable::set(
  self : ValueTable,
  address : Address,
  value : @value.Value,
) -> Unit {
  let index = self.lower_bound(address)
  if index == self.addresses.length() {
    self.addresses.push(address)
    self.values.push(value)
  } else if self.addresses[index] == address {
    self.values[index] = value
  } else {
    self.addresses.insert(index, address)
    self.values.insert(index, value)
  }
}

///|
/// Removes each value from `start` to the address before `end`.
fn ValueTable::remove_range(
  self : ValueTable,
  start : Address,
  end : Address,
) -> Unit {
  let first = self.lower_bound(start)
  let last = self.lower_bound(end)
  if first < last {
    self.addresses.drain(first, last) |> ignore
    self.values.drain(first, last) |> ignore
  }
}

///|
/// Removes each value at the address or after it.
fn ValueTable::remove_from(self : ValueTable, start : Address) -> Unit {
  let first = self.lower_bound(start)
  self.addresses.truncate(first)
  self.values.truncate(first)
}
