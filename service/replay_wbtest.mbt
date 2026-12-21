///|
async test "a port given before is not given again though nothing listens on it" {
  // The system picks in sequence: the ports after this one are its next.
  let last = free_ports(1)[0]
  let before = Array::makei(100, n => last + 1 + n)
  for port in before {
    given_ports.insert(port)
  }
  let ports = free_ports(2)
  assert_true(ports[0] != ports[1])
  for port in ports {
    assert_false(before.contains(port), msg="\{port} given twice")
  }
}

///|
test "a group that cannot start answers its errno, not a group" {
  // The log's directory does not exist, so the spawn fails with ENOENT.
  let started = start_group(
    "The product", ".", "exec true", "/nonexistent-trot-cli-dir/up.log",
  )
  assert_eq(started, Err("The product could not start: errno 2"))
}
