///|
test "Assist accepts WSL2 9p drive sources only with an unambiguous matching drvfs C share" {
  let prefix = "22 18 0:42 / /mnt/c rw,noatime - 9p "
  let options = " rw,aname=drvfs;path=C:\\;uid=1000;gid=1000;cache=5"
  let observed = prefix + "C:\\134" + options
  @expect.expect_all(s => {
    for source in ["C:\\134", "C:\\", "drvfs"] {
      s.expect(assist_windows_mount(prefix + source + options)).to_be_true()
    }
    for
      invalid in [
        prefix + "D:\\134" + options,
        prefix + "C:\\134folder" + options,
        prefix + "C:\\134 rw",
        observed.replace(old="path=C:", new="path=D:"),
        observed.replace(old="path=C:", new="path=C:\\folder"),
        observed.replace(old="aname=", new="notaname="),
        observed + ",aname=drvfs;path=D:\\;",
        observed + ";path=D:\\;",
        observed + "\n" + observed,
        observed.replace(old="/mnt/c", new="/mnt/C"),
      ] {
      s.expect(assist_windows_mount(invalid)).to_be_false()
    }
  })
}
