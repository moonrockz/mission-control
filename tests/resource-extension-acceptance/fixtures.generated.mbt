// Generated from kits/contract/v1/outline by `mise run extension:fixtures`.
// Do not edit it by hand.

///|
let fixture_byte_order_mark : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply_base64": "77u/eyJwYXJ0cyI6W119",
  #|  "expected": {
  #|    "Error": "NotJson"
  #|  }
  #|}

///|
let fixture_bytes_not_utf8 : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply_base64": "//4=",
  #|  "expected": {
  #|    "Error": "NotUtf8"
  #|  }
  #|}

///|
let fixture_character_outside_the_bmp : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "😀 ok"
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": "Paragraph",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 2,
  #|            "end": 4
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Outline": [
  #|      "0 Paragraph 2-4"
  #|    ]
  #|  }
  #|}

///|
let fixture_custom_kind_without_a_name : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": {
  #|          "Custom": {
  #|            "name": ""
  #|          }
  #|        },
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 0,
  #|            "end": 5
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Error": "InvalidOutline EmptyCustomKind 0"
  #|  }
  #|}

///|
let fixture_custom_kind : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": {
  #|          "Custom": {
  #|            "name": "slide"
  #|          }
  #|        },
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 0,
  #|            "end": 5
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Outline": [
  #|      "0 Custom slide 0-5"
  #|    ]
  #|  }
  #|}

///|
let fixture_end_before_the_start : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": "Paragraph",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 9,
  #|            "end": 4
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Error": "InvalidRange $.parts[0].selector.TextSpan 9 4 EndBeforeStart"
  #|  }
  #|}

///|
let fixture_integer_in_a_different_form : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply_base64": "eyJwYXJ0cyI6W3sia2luZCI6IlBhcmFncmFwaCIsInNlbGVjdG9yIjp7IlRleHRTcGFuIjp7InN0YXJ0IjowLjAsImVuZCI6MWUxfX19XX0=",
  #|  "expected": {
  #|    "Outline": [
  #|      "0 Paragraph 0-10"
  #|    ]
  #|  }
  #|}

///|
let fixture_key_two_times : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply_base64": "eyJwYXJ0cyI6IFt7ImtpbmQiOiAiTGlzdCIsICJraW5kIjogIlBhcmFncmFwaCIsICJzZWxlY3RvciI6IHsiVGV4dFNwYW4iOiB7InN0YXJ0IjogMCwgImVuZCI6IDV9fX1dfQ==",
  #|  "expected": {
  #|    "Outline": [
  #|      "0 Paragraph 0-5"
  #|    ]
  #|  }
  #|}

///|
let fixture_negative_start : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": "Paragraph",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": -1,
  #|            "end": 4
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Error": "InvalidRange $.parts[0].selector.TextSpan -1 4 NegativeStart"
  #|  }
  #|}

///|
let fixture_nesting_over_the_limit : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply_base64": "W1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbW1tbXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1dXV1d",
  #|  "expected": {
  #|    "Error": "NestedTooDeep 128"
  #|  }
  #|}

///|
let fixture_null_title : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply_base64": "eyJwYXJ0cyI6W3sia2luZCI6IlBhcmFncmFwaCIsInRpdGxlIjpudWxsLCJzZWxlY3RvciI6eyJUZXh0U3BhbiI6eyJzdGFydCI6MCwiZW5kIjo1fX19XX0=",
  #|  "expected": {
  #|    "Error": "NullValue $.parts[0].title"
  #|  }
  #|}

///|
let fixture_number_with_a_fraction : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": "Paragraph",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 1.5,
  #|            "end": 5
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Error": "WrongValue $.parts[0].selector.TextSpan.start Integer"
  #|  }
  #|}

///|
let fixture_one_part_not_valid : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": "Paragraph",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 0,
  #|            "end": 5
  #|          }
  #|        }
  #|      },
  #|      {
  #|        "kind": "Paragraph",
  #|        "title": "Intro",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 6,
  #|            "end": 24
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Error": "InvalidOutline UnexpectedTitle 1"
  #|  }
  #|}

///|
let fixture_outline_at_the_depth_limit : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": {
  #|          "Section": {
  #|            "level": 1
  #|          }
  #|        },
  #|        "title": "s",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 0,
  #|            "end": 1
  #|          }
  #|        },
  #|        "parts": [
  #|          {
  #|            "kind": {
  #|              "Section": {
  #|                "level": 1
  #|              }
  #|            },
  #|            "title": "s",
  #|            "selector": {
  #|              "TextSpan": {
  #|                "start": 0,
  #|                "end": 1
  #|              }
  #|            },
  #|            "parts": [
  #|              {
  #|                "kind": {
  #|                  "Section": {
  #|                    "level": 1
  #|                  }
  #|                },
  #|                "title": "s",
  #|                "selector": {
  #|                  "TextSpan": {
  #|                    "start": 0,
  #|                    "end": 1
  #|                  }
  #|                },
  #|                "parts": [
  #|                  {
  #|                    "kind": {
  #|                      "Section": {
  #|                        "level": 1
  #|                      }
  #|                    },
  #|                    "title": "s",
  #|                    "selector": {
  #|                      "TextSpan": {
  #|                        "start": 0,
  #|                        "end": 1
  #|                      }
  #|                    },
  #|                    "parts": [
  #|                      {
  #|                        "kind": {
  #|                          "Section": {
  #|                            "level": 1
  #|                          }
  #|                        },
  #|                        "title": "s",
  #|                        "selector": {
  #|                          "TextSpan": {
  #|                            "start": 0,
  #|                            "end": 1
  #|                          }
  #|                        },
  #|                        "parts": [
  #|                          {
  #|                            "kind": {
  #|                              "Section": {
  #|                                "level": 1
  #|                              }
  #|                            },
  #|                            "title": "s",
  #|                            "selector": {
  #|                              "TextSpan": {
  #|                                "start": 0,
  #|                                "end": 1
  #|                              }
  #|                            },
  #|                            "parts": [
  #|                              {
  #|                                "kind": {
  #|                                  "Section": {
  #|                                    "level": 1
  #|                                  }
  #|                                },
  #|                                "title": "s",
  #|                                "selector": {
  #|                                  "TextSpan": {
  #|                                    "start": 0,
  #|                                    "end": 1
  #|                                  }
  #|                                },
  #|                                "parts": [
  #|                                  {
  #|                                    "kind": {
  #|                                      "Section": {
  #|                                        "level": 1
  #|                                      }
  #|                                    },
  #|                                    "title": "s",
  #|                                    "selector": {
  #|                                      "TextSpan": {
  #|                                        "start": 0,
  #|                                        "end": 1
  #|                                      }
  #|                                    },
  #|                                    "parts": [
  #|                                      {
  #|                                        "kind": {
  #|                                          "Section": {
  #|                                            "level": 1
  #|                                          }
  #|                                        },
  #|                                        "title": "s",
  #|                                        "selector": {
  #|                                          "TextSpan": {
  #|                                            "start": 0,
  #|                                            "end": 1
  #|                                          }
  #|                                        },
  #|                                        "parts": [
  #|                                          {
  #|                                            "kind": {
  #|                                              "Section": {
  #|                                                "level": 1
  #|                                              }
  #|                                            },
  #|                                            "title": "s",
  #|                                            "selector": {
  #|                                              "TextSpan": {
  #|                                                "start": 0,
  #|                                                "end": 1
  #|                                              }
  #|                                            },
  #|                                            "parts": [
  #|                                              {
  #|                                                "kind": {
  #|                                                  "Section": {
  #|                                                    "level": 1
  #|                                                  }
  #|                                                },
  #|                                                "title": "s",
  #|                                                "selector": {
  #|                                                  "TextSpan": {
  #|                                                    "start": 0,
  #|                                                    "end": 1
  #|                                                  }
  #|                                                },
  #|                                                "parts": [
  #|                                                  {
  #|                                                    "kind": {
  #|                                                      "Section": {
  #|                                                        "level": 1
  #|                                                      }
  #|                                                    },
  #|                                                    "title": "s",
  #|                                                    "selector": {
  #|                                                      "TextSpan": {
  #|                                                        "start": 0,
  #|                                                        "end": 1
  #|                                                      }
  #|                                                    },
  #|                                                    "parts": [
  #|                                                      {
  #|                                                        "kind": {
  #|                                                          "Section": {
  #|                                                            "level": 1
  #|                                                          }
  #|                                                        },
  #|                                                        "title": "s",
  #|                                                        "selector": {
  #|                                                          "TextSpan": {
  #|                                                            "start": 0,
  #|                                                            "end": 1
  #|                                                          }
  #|                                                        },
  #|                                                        "parts": [
  #|                                                          {
  #|                                                            "kind": {
  #|                                                              "Section": {
  #|                                                                "level": 1
  #|                                                              }
  #|                                                            },
  #|                                                            "title": "s",
  #|                                                            "selector": {
  #|                                                              "TextSpan": {
  #|                                                                "start": 0,
  #|                                                                "end": 1
  #|                                                              }
  #|                                                            },
  #|                                                            "parts": [
  #|                                                              {
  #|                                                                "kind": {
  #|                                                                  "Section": {
  #|                                                                    "level": 1
  #|                                                                  }
  #|                                                                },
  #|                                                                "title": "s",
  #|                                                                "selector": {
  #|                                                                  "TextSpan": {
  #|                                                                    "start": 0,
  #|                                                                    "end": 1
  #|                                                                  }
  #|                                                                },
  #|                                                                "parts": [
  #|                                                                  {
  #|                                                                    "kind": {
  #|                                                                      "Section": {
  #|                                                                        "level": 1
  #|                                                                      }
  #|                                                                    },
  #|                                                                    "title": "s",
  #|                                                                    "selector": {
  #|                                                                      "TextSpan": {
  #|                                                                        "start": 0,
  #|                                                                        "end": 1
  #|                                                                      }
  #|                                                                    },
  #|                                                                    "parts": [
  #|                                                                      {
  #|                                                                        "kind": {
  #|                                                                          "Section": {
  #|                                                                            "level": 1
  #|                                                                          }
  #|                                                                        },
  #|                                                                        "title": "s",
  #|                                                                        "selector": {
  #|                                                                          "TextSpan": {
  #|                                                                            "start": 0,
  #|                                                                            "end": 1
  #|                                                                          }
  #|                                                                        },
  #|                                                                        "parts": [
  #|                                                                          {
  #|                                                                            "kind": {
  #|                                                                              "Section": {
  #|                                                                                "level": 1
  #|                                                                              }
  #|                                                                            },
  #|                                                                            "title": "s",
  #|                                                                            "selector": {
  #|                                                                              "TextSpan": {
  #|                                                                                "start": 0,
  #|                                                                                "end": 1
  #|                                                                              }
  #|                                                                            },
  #|                                                                            "parts": [
  #|                                                                              {
  #|                                                                                "kind": {
  #|                                                                                  "Section": {
  #|                                                                                    "level": 1
  #|                                                                                  }
  #|                                                                                },
  #|                                                                                "title": "s",
  #|                                                                                "selector": {
  #|                                                                                  "TextSpan": {
  #|                                                                                    "start": 0,
  #|                                                                                    "end": 1
  #|                                                                                  }
  #|                                                                                },
  #|                                                                                "parts": [
  #|                                                                                  {
  #|                                                                                    "kind": {
  #|                                                                                      "Section": {
  #|                                                                                        "level": 1
  #|                                                                                      }
  #|                                                                                    },
  #|                                                                                    "title": "s",
  #|                                                                                    "selector": {
  #|                                                                                      "TextSpan": {
  #|                                                                                        "start": 0,
  #|                                                                                        "end": 1
  #|                                                                                      }
  #|                                                                                    },
  #|                                                                                    "parts": [
  #|                                                                                      {
  #|                                                                                        "kind": {
  #|                                                                                          "Section": {
  #|                                                                                            "level": 1
  #|                                                                                          }
  #|                                                                                        },
  #|                                                                                        "title": "s",
  #|                                                                                        "selector": {
  #|                                                                                          "TextSpan": {
  #|                                                                                            "start": 0,
  #|                                                                                            "end": 1
  #|                                                                                          }
  #|                                                                                        },
  #|                                                                                        "parts": [
  #|                                                                                          {
  #|                                                                                            "kind": {
  #|                                                                                              "Section": {
  #|                                                                                                "level": 1
  #|                                                                                              }
  #|                                                                                            },
  #|                                                                                            "title": "s",
  #|                                                                                            "selector": {
  #|                                                                                              "TextSpan": {
  #|                                                                                                "start": 0,
  #|                                                                                                "end": 1
  #|                                                                                              }
  #|                                                                                            },
  #|                                                                                            "parts": [
  #|                                                                                              {
  #|                                                                                                "kind": {
  #|                                                                                                  "Section": {
  #|                                                                                                    "level": 1
  #|                                                                                                  }
  #|                                                                                                },
  #|                                                                                                "title": "s",
  #|                                                                                                "selector": {
  #|                                                                                                  "TextSpan": {
  #|                                                                                                    "start": 0,
  #|                                                                                                    "end": 1
  #|                                                                                                  }
  #|                                                                                                },
  #|                                                                                                "parts": [
  #|                                                                                                  {
  #|                                                                                                    "kind": {
  #|                                                                                                      "Section": {
  #|                                                                                                        "level": 1
  #|                                                                                                      }
  #|                                                                                                    },
  #|                                                                                                    "title": "s",
  #|                                                                                                    "selector": {
  #|                                                                                                      "TextSpan": {
  #|                                                                                                        "start": 0,
  #|                                                                                                        "end": 1
  #|                                                                                                      }
  #|                                                                                                    },
  #|                                                                                                    "parts": [
  #|                                                                                                      {
  #|                                                                                                        "kind": {
  #|                                                                                                          "Section": {
  #|                                                                                                            "level": 1
  #|                                                                                                          }
  #|                                                                                                        },
  #|                                                                                                        "title": "s",
  #|                                                                                                        "selector": {
  #|                                                                                                          "TextSpan": {
  #|                                                                                                            "start": 0,
  #|                                                                                                            "end": 1
  #|                                                                                                          }
  #|                                                                                                        },
  #|                                                                                                        "parts": [
  #|                                                                                                          {
  #|                                                                                                            "kind": {
  #|                                                                                                              "Section": {
  #|                                                                                                                "level": 1
  #|                                                                                                              }
  #|                                                                                                            },
  #|                                                                                                            "title": "s",
  #|                                                                                                            "selector": {
  #|                                                                                                              "TextSpan": {
  #|                                                                                                                "start": 0,
  #|                                                                                                                "end": 1
  #|                                                                                                              }
  #|                                                                                                            },
  #|                                                                                                            "parts": [
  #|                                                                                                              {
  #|                                                                                                                "kind": {
  #|                                                                                                                  "Section": {
  #|                                                                                                                    "level": 1
  #|                                                                                                                  }
  #|                                                                                                                },
  #|                                                                                                                "title": "s",
  #|                                                                                                                "selector": {
  #|                                                                                                                  "TextSpan": {
  #|                                                                                                                    "start": 0,
  #|                                                                                                                    "end": 1
  #|                                                                                                                  }
  #|                                                                                                                },
  #|                                                                                                                "parts": [
  #|                                                                                                                  {
  #|                                                                                                                    "kind": {
  #|                                                                                                                      "Section": {
  #|                                                                                                                        "level": 1
  #|                                                                                                                      }
  #|                                                                                                                    },
  #|                                                                                                                    "title": "s",
  #|                                                                                                                    "selector": {
  #|                                                                                                                      "TextSpan": {
  #|                                                                                                                        "start": 0,
  #|                                                                                                                        "end": 1
  #|                                                                                                                      }
  #|                                                                                                                    },
  #|                                                                                                                    "parts": [
  #|                                                                                                                      {
  #|                                                                                                                        "kind": {
  #|                                                                                                                          "Section": {
  #|                                                                                                                            "level": 1
  #|                                                                                                                          }
  #|                                                                                                                        },
  #|                                                                                                                        "title": "s",
  #|                                                                                                                        "selector": {
  #|                                                                                                                          "TextSpan": {
  #|                                                                                                                            "start": 0,
  #|                                                                                                                            "end": 1
  #|                                                                                                                          }
  #|                                                                                                                        },
  #|                                                                                                                        "parts": [
  #|                                                                                                                          {
  #|                                                                                                                            "kind": {
  #|                                                                                                                              "Section": {
  #|                                                                                                                                "level": 1
  #|                                                                                                                              }
  #|                                                                                                                            },
  #|                                                                                                                            "title": "s",
  #|                                                                                                                            "selector": {
  #|                                                                                                                              "TextSpan": {
  #|                                                                                                                                "start": 0,
  #|                                                                                                                                "end": 1
  #|                                                                                                                              }
  #|                                                                                                                            },
  #|                                                                                                                            "parts": [
  #|                                                                                                                              {
  #|                                                                                                                                "kind": {
  #|                                                                                                                                  "Section": {
  #|                                                                                                                                    "level": 1
  #|                                                                                                                                  }
  #|                                                                                                                                },
  #|                                                                                                                                "title": "s",
  #|                                                                                                                                "selector": {
  #|                                                                                                                                  "TextSpan": {
  #|                                                                                                                                    "start": 0,
  #|                                                                                                                                    "end": 1
  #|                                                                                                                                  }
  #|                                                                                                                                },
  #|                                                                                                                                "parts": [
  #|                                                                                                                                  {
  #|                                                                                                                                    "kind": {
  #|                                                                                                                                      "Section": {
  #|                                                                                                                                        "level": 1
  #|                                                                                                                                      }
  #|                                                                                                                                    },
  #|                                                                                                                                    "title": "s",
  #|                                                                                                                                    "selector": {
  #|                                                                                                                                      "TextSpan": {
  #|                                                                                                                                        "start": 0,
  #|                                                                                                                                        "end": 1
  #|                                                                                                                                      }
  #|                                                                                                                                    }
  #|                                                                                                                                  }
  #|                                                                                                                                ]
  #|                                                                                                                              }
  #|                                                                                                                            ]
  #|                                                                                                                          }
  #|                                                                                                                        ]
  #|                                                                                                                      }
  #|                                                                                                                    ]
  #|                                                                                                                  }
  #|                                                                                                                ]
  #|                                                                                                              }
  #|                                                                                                            ]
  #|                                                                                                          }
  #|                                                                                                        ]
  #|                                                                                                      }
  #|                                                                                                    ]
  #|                                                                                                  }
  #|                                                                                                ]
  #|                                                                                              }
  #|                                                                                            ]
  #|                                                                                          }
  #|                                                                                        ]
  #|                                                                                      }
  #|                                                                                    ]
  #|                                                                                  }
  #|                                                                                ]
  #|                                                                              }
  #|                                                                            ]
  #|                                                                          }
  #|                                                                        ]
  #|                                                                      }
  #|                                                                    ]
  #|                                                                  }
  #|                                                                ]
  #|                                                              }
  #|                                                            ]
  #|                                                          }
  #|                                                        ]
  #|                                                      }
  #|                                                    ]
  #|                                                  }
  #|                                                ]
  #|                                              }
  #|                                            ]
  #|                                          }
  #|                                        ]
  #|                                      }
  #|                                    ]
  #|                                  }
  #|                                ]
  #|                              }
  #|                            ]
  #|                          }
  #|                        ]
  #|                      }
  #|                    ]
  #|                  }
  #|                ]
  #|              }
  #|            ]
  #|          }
  #|        ]
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Outline": [
  #|      "0 Section 1 0-1 \"s\"",
  #|      "0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\"",
  #|      "0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0 Section 1 0-1 \"s\""
  #|    ]
  #|  }
  #|}

///|
let fixture_part_outside_its_parent : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": {
  #|          "Section": {
  #|            "level": 1
  #|          }
  #|        },
  #|        "title": "Fixes",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 0,
  #|            "end": 10
  #|          }
  #|        },
  #|        "parts": [
  #|          {
  #|            "kind": "Paragraph",
  #|            "selector": {
  #|              "TextSpan": {
  #|                "start": 8,
  #|                "end": 14
  #|              }
  #|            }
  #|          }
  #|        ]
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Error": "InvalidOutline RangeOutsideParent 0.0"
  #|  }
  #|}

///|
let fixture_part_without_a_selector : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": "Paragraph"
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Error": "MissingKey $.parts[0] selector"
  #|  }
  #|}

///|
let fixture_parts_too_deep : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": {
  #|          "Section": {
  #|            "level": 1
  #|          }
  #|        },
  #|        "title": "s",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 0,
  #|            "end": 1
  #|          }
  #|        },
  #|        "parts": [
  #|          {
  #|            "kind": {
  #|              "Section": {
  #|                "level": 1
  #|              }
  #|            },
  #|            "title": "s",
  #|            "selector": {
  #|              "TextSpan": {
  #|                "start": 0,
  #|                "end": 1
  #|              }
  #|            },
  #|            "parts": [
  #|              {
  #|                "kind": {
  #|                  "Section": {
  #|                    "level": 1
  #|                  }
  #|                },
  #|                "title": "s",
  #|                "selector": {
  #|                  "TextSpan": {
  #|                    "start": 0,
  #|                    "end": 1
  #|                  }
  #|                },
  #|                "parts": [
  #|                  {
  #|                    "kind": {
  #|                      "Section": {
  #|                        "level": 1
  #|                      }
  #|                    },
  #|                    "title": "s",
  #|                    "selector": {
  #|                      "TextSpan": {
  #|                        "start": 0,
  #|                        "end": 1
  #|                      }
  #|                    },
  #|                    "parts": [
  #|                      {
  #|                        "kind": {
  #|                          "Section": {
  #|                            "level": 1
  #|                          }
  #|                        },
  #|                        "title": "s",
  #|                        "selector": {
  #|                          "TextSpan": {
  #|                            "start": 0,
  #|                            "end": 1
  #|                          }
  #|                        },
  #|                        "parts": [
  #|                          {
  #|                            "kind": {
  #|                              "Section": {
  #|                                "level": 1
  #|                              }
  #|                            },
  #|                            "title": "s",
  #|                            "selector": {
  #|                              "TextSpan": {
  #|                                "start": 0,
  #|                                "end": 1
  #|                              }
  #|                            },
  #|                            "parts": [
  #|                              {
  #|                                "kind": {
  #|                                  "Section": {
  #|                                    "level": 1
  #|                                  }
  #|                                },
  #|                                "title": "s",
  #|                                "selector": {
  #|                                  "TextSpan": {
  #|                                    "start": 0,
  #|                                    "end": 1
  #|                                  }
  #|                                },
  #|                                "parts": [
  #|                                  {
  #|                                    "kind": {
  #|                                      "Section": {
  #|                                        "level": 1
  #|                                      }
  #|                                    },
  #|                                    "title": "s",
  #|                                    "selector": {
  #|                                      "TextSpan": {
  #|                                        "start": 0,
  #|                                        "end": 1
  #|                                      }
  #|                                    },
  #|                                    "parts": [
  #|                                      {
  #|                                        "kind": {
  #|                                          "Section": {
  #|                                            "level": 1
  #|                                          }
  #|                                        },
  #|                                        "title": "s",
  #|                                        "selector": {
  #|                                          "TextSpan": {
  #|                                            "start": 0,
  #|                                            "end": 1
  #|                                          }
  #|                                        },
  #|                                        "parts": [
  #|                                          {
  #|                                            "kind": {
  #|                                              "Section": {
  #|                                                "level": 1
  #|                                              }
  #|                                            },
  #|                                            "title": "s",
  #|                                            "selector": {
  #|                                              "TextSpan": {
  #|                                                "start": 0,
  #|                                                "end": 1
  #|                                              }
  #|                                            },
  #|                                            "parts": [
  #|                                              {
  #|                                                "kind": {
  #|                                                  "Section": {
  #|                                                    "level": 1
  #|                                                  }
  #|                                                },
  #|                                                "title": "s",
  #|                                                "selector": {
  #|                                                  "TextSpan": {
  #|                                                    "start": 0,
  #|                                                    "end": 1
  #|                                                  }
  #|                                                },
  #|                                                "parts": [
  #|                                                  {
  #|                                                    "kind": {
  #|                                                      "Section": {
  #|                                                        "level": 1
  #|                                                      }
  #|                                                    },
  #|                                                    "title": "s",
  #|                                                    "selector": {
  #|                                                      "TextSpan": {
  #|                                                        "start": 0,
  #|                                                        "end": 1
  #|                                                      }
  #|                                                    },
  #|                                                    "parts": [
  #|                                                      {
  #|                                                        "kind": {
  #|                                                          "Section": {
  #|                                                            "level": 1
  #|                                                          }
  #|                                                        },
  #|                                                        "title": "s",
  #|                                                        "selector": {
  #|                                                          "TextSpan": {
  #|                                                            "start": 0,
  #|                                                            "end": 1
  #|                                                          }
  #|                                                        },
  #|                                                        "parts": [
  #|                                                          {
  #|                                                            "kind": {
  #|                                                              "Section": {
  #|                                                                "level": 1
  #|                                                              }
  #|                                                            },
  #|                                                            "title": "s",
  #|                                                            "selector": {
  #|                                                              "TextSpan": {
  #|                                                                "start": 0,
  #|                                                                "end": 1
  #|                                                              }
  #|                                                            },
  #|                                                            "parts": [
  #|                                                              {
  #|                                                                "kind": {
  #|                                                                  "Section": {
  #|                                                                    "level": 1
  #|                                                                  }
  #|                                                                },
  #|                                                                "title": "s",
  #|                                                                "selector": {
  #|                                                                  "TextSpan": {
  #|                                                                    "start": 0,
  #|                                                                    "end": 1
  #|                                                                  }
  #|                                                                },
  #|                                                                "parts": [
  #|                                                                  {
  #|                                                                    "kind": {
  #|                                                                      "Section": {
  #|                                                                        "level": 1
  #|                                                                      }
  #|                                                                    },
  #|                                                                    "title": "s",
  #|                                                                    "selector": {
  #|                                                                      "TextSpan": {
  #|                                                                        "start": 0,
  #|                                                                        "end": 1
  #|                                                                      }
  #|                                                                    },
  #|                                                                    "parts": [
  #|                                                                      {
  #|                                                                        "kind": {
  #|                                                                          "Section": {
  #|                                                                            "level": 1
  #|                                                                          }
  #|                                                                        },
  #|                                                                        "title": "s",
  #|                                                                        "selector": {
  #|                                                                          "TextSpan": {
  #|                                                                            "start": 0,
  #|                                                                            "end": 1
  #|                                                                          }
  #|                                                                        },
  #|                                                                        "parts": [
  #|                                                                          {
  #|                                                                            "kind": {
  #|                                                                              "Section": {
  #|                                                                                "level": 1
  #|                                                                              }
  #|                                                                            },
  #|                                                                            "title": "s",
  #|                                                                            "selector": {
  #|                                                                              "TextSpan": {
  #|                                                                                "start": 0,
  #|                                                                                "end": 1
  #|                                                                              }
  #|                                                                            },
  #|                                                                            "parts": [
  #|                                                                              {
  #|                                                                                "kind": {
  #|                                                                                  "Section": {
  #|                                                                                    "level": 1
  #|                                                                                  }
  #|                                                                                },
  #|                                                                                "title": "s",
  #|                                                                                "selector": {
  #|                                                                                  "TextSpan": {
  #|                                                                                    "start": 0,
  #|                                                                                    "end": 1
  #|                                                                                  }
  #|                                                                                },
  #|                                                                                "parts": [
  #|                                                                                  {
  #|                                                                                    "kind": {
  #|                                                                                      "Section": {
  #|                                                                                        "level": 1
  #|                                                                                      }
  #|                                                                                    },
  #|                                                                                    "title": "s",
  #|                                                                                    "selector": {
  #|                                                                                      "TextSpan": {
  #|                                                                                        "start": 0,
  #|                                                                                        "end": 1
  #|                                                                                      }
  #|                                                                                    },
  #|                                                                                    "parts": [
  #|                                                                                      {
  #|                                                                                        "kind": {
  #|                                                                                          "Section": {
  #|                                                                                            "level": 1
  #|                                                                                          }
  #|                                                                                        },
  #|                                                                                        "title": "s",
  #|                                                                                        "selector": {
  #|                                                                                          "TextSpan": {
  #|                                                                                            "start": 0,
  #|                                                                                            "end": 1
  #|                                                                                          }
  #|                                                                                        },
  #|                                                                                        "parts": [
  #|                                                                                          {
  #|                                                                                            "kind": {
  #|                                                                                              "Section": {
  #|                                                                                                "level": 1
  #|                                                                                              }
  #|                                                                                            },
  #|                                                                                            "title": "s",
  #|                                                                                            "selector": {
  #|                                                                                              "TextSpan": {
  #|                                                                                                "start": 0,
  #|                                                                                                "end": 1
  #|                                                                                              }
  #|                                                                                            },
  #|                                                                                            "parts": [
  #|                                                                                              {
  #|                                                                                                "kind": {
  #|                                                                                                  "Section": {
  #|                                                                                                    "level": 1
  #|                                                                                                  }
  #|                                                                                                },
  #|                                                                                                "title": "s",
  #|                                                                                                "selector": {
  #|                                                                                                  "TextSpan": {
  #|                                                                                                    "start": 0,
  #|                                                                                                    "end": 1
  #|                                                                                                  }
  #|                                                                                                },
  #|                                                                                                "parts": [
  #|                                                                                                  {
  #|                                                                                                    "kind": {
  #|                                                                                                      "Section": {
  #|                                                                                                        "level": 1
  #|                                                                                                      }
  #|                                                                                                    },
  #|                                                                                                    "title": "s",
  #|                                                                                                    "selector": {
  #|                                                                                                      "TextSpan": {
  #|                                                                                                        "start": 0,
  #|                                                                                                        "end": 1
  #|                                                                                                      }
  #|                                                                                                    },
  #|                                                                                                    "parts": [
  #|                                                                                                      {
  #|                                                                                                        "kind": {
  #|                                                                                                          "Section": {
  #|                                                                                                            "level": 1
  #|                                                                                                          }
  #|                                                                                                        },
  #|                                                                                                        "title": "s",
  #|                                                                                                        "selector": {
  #|                                                                                                          "TextSpan": {
  #|                                                                                                            "start": 0,
  #|                                                                                                            "end": 1
  #|                                                                                                          }
  #|                                                                                                        },
  #|                                                                                                        "parts": [
  #|                                                                                                          {
  #|                                                                                                            "kind": {
  #|                                                                                                              "Section": {
  #|                                                                                                                "level": 1
  #|                                                                                                              }
  #|                                                                                                            },
  #|                                                                                                            "title": "s",
  #|                                                                                                            "selector": {
  #|                                                                                                              "TextSpan": {
  #|                                                                                                                "start": 0,
  #|                                                                                                                "end": 1
  #|                                                                                                              }
  #|                                                                                                            },
  #|                                                                                                            "parts": [
  #|                                                                                                              {
  #|                                                                                                                "kind": {
  #|                                                                                                                  "Section": {
  #|                                                                                                                    "level": 1
  #|                                                                                                                  }
  #|                                                                                                                },
  #|                                                                                                                "title": "s",
  #|                                                                                                                "selector": {
  #|                                                                                                                  "TextSpan": {
  #|                                                                                                                    "start": 0,
  #|                                                                                                                    "end": 1
  #|                                                                                                                  }
  #|                                                                                                                },
  #|                                                                                                                "parts": [
  #|                                                                                                                  {
  #|                                                                                                                    "kind": {
  #|                                                                                                                      "Section": {
  #|                                                                                                                        "level": 1
  #|                                                                                                                      }
  #|                                                                                                                    },
  #|                                                                                                                    "title": "s",
  #|                                                                                                                    "selector": {
  #|                                                                                                                      "TextSpan": {
  #|                                                                                                                        "start": 0,
  #|                                                                                                                        "end": 1
  #|                                                                                                                      }
  #|                                                                                                                    },
  #|                                                                                                                    "parts": [
  #|                                                                                                                      {
  #|                                                                                                                        "kind": {
  #|                                                                                                                          "Section": {
  #|                                                                                                                            "level": 1
  #|                                                                                                                          }
  #|                                                                                                                        },
  #|                                                                                                                        "title": "s",
  #|                                                                                                                        "selector": {
  #|                                                                                                                          "TextSpan": {
  #|                                                                                                                            "start": 0,
  #|                                                                                                                            "end": 1
  #|                                                                                                                          }
  #|                                                                                                                        },
  #|                                                                                                                        "parts": [
  #|                                                                                                                          {
  #|                                                                                                                            "kind": {
  #|                                                                                                                              "Section": {
  #|                                                                                                                                "level": 1
  #|                                                                                                                              }
  #|                                                                                                                            },
  #|                                                                                                                            "title": "s",
  #|                                                                                                                            "selector": {
  #|                                                                                                                              "TextSpan": {
  #|                                                                                                                                "start": 0,
  #|                                                                                                                                "end": 1
  #|                                                                                                                              }
  #|                                                                                                                            },
  #|                                                                                                                            "parts": [
  #|                                                                                                                              {
  #|                                                                                                                                "kind": {
  #|                                                                                                                                  "Section": {
  #|                                                                                                                                    "level": 1
  #|                                                                                                                                  }
  #|                                                                                                                                },
  #|                                                                                                                                "title": "s",
  #|                                                                                                                                "selector": {
  #|                                                                                                                                  "TextSpan": {
  #|                                                                                                                                    "start": 0,
  #|                                                                                                                                    "end": 1
  #|                                                                                                                                  }
  #|                                                                                                                                },
  #|                                                                                                                                "parts": [
  #|                                                                                                                                  {
  #|                                                                                                                                    "kind": {
  #|                                                                                                                                      "Section": {
  #|                                                                                                                                        "level": 1
  #|                                                                                                                                      }
  #|                                                                                                                                    },
  #|                                                                                                                                    "title": "s",
  #|                                                                                                                                    "selector": {
  #|                                                                                                                                      "TextSpan": {
  #|                                                                                                                                        "start": 0,
  #|                                                                                                                                        "end": 1
  #|                                                                                                                                      }
  #|                                                                                                                                    },
  #|                                                                                                                                    "parts": [
  #|                                                                                                                                      {
  #|                                                                                                                                        "kind": {
  #|                                                                                                                                          "Section": {
  #|                                                                                                                                            "level": 1
  #|                                                                                                                                          }
  #|                                                                                                                                        },
  #|                                                                                                                                        "title": "s",
  #|                                                                                                                                        "selector": {
  #|                                                                                                                                          "TextSpan": {
  #|                                                                                                                                            "start": 0,
  #|                                                                                                                                            "end": 1
  #|                                                                                                                                          }
  #|                                                                                                                                        }
  #|                                                                                                                                      }
  #|                                                                                                                                    ]
  #|                                                                                                                                  }
  #|                                                                                                                                ]
  #|                                                                                                                              }
  #|                                                                                                                            ]
  #|                                                                                                                          }
  #|                                                                                                                        ]
  #|                                                                                                                      }
  #|                                                                                                                    ]
  #|                                                                                                                  }
  #|                                                                                                                ]
  #|                                                                                                              }
  #|                                                                                                            ]
  #|                                                                                                          }
  #|                                                                                                        ]
  #|                                                                                                      }
  #|                                                                                                    ]
  #|                                                                                                  }
  #|                                                                                                ]
  #|                                                                                              }
  #|                                                                                            ]
  #|                                                                                          }
  #|                                                                                        ]
  #|                                                                                      }
  #|                                                                                    ]
  #|                                                                                  }
  #|                                                                                ]
  #|                                                                              }
  #|                                                                            ]
  #|                                                                          }
  #|                                                                        ]
  #|                                                                      }
  #|                                                                    ]
  #|                                                                  }
  #|                                                                ]
  #|                                                              }
  #|                                                            ]
  #|                                                          }
  #|                                                        ]
  #|                                                      }
  #|                                                    ]
  #|                                                  }
  #|                                                ]
  #|                                              }
  #|                                            ]
  #|                                          }
  #|                                        ]
  #|                                      }
  #|                                    ]
  #|                                  }
  #|                                ]
  #|                              }
  #|                            ]
  #|                          }
  #|                        ]
  #|                      }
  #|                    ]
  #|                  }
  #|                ]
  #|              }
  #|            ]
  #|          }
  #|        ]
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Error": "PartsTooDeep $.parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts[0].parts 32"
  #|  }
  #|}

///|
let fixture_range_after_the_end_of_the_text : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": "Paragraph",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 6,
  #|            "end": 30
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Error": "InvalidOutline RangePastTextEnd 0"
  #|  }
  #|}

///|
let fixture_reply_of_the_example : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": {
  #|          "Section": {
  #|            "level": 1
  #|          }
  #|        },
  #|        "title": "Fixes",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 0,
  #|            "end": 24
  #|          }
  #|        },
  #|        "parts": [
  #|          {
  #|            "kind": "Paragraph",
  #|            "selector": {
  #|              "TextSpan": {
  #|                "start": 6,
  #|                "end": 24
  #|              }
  #|            }
  #|          }
  #|        ]
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Outline": [
  #|      "0 Section 1 0-24 \"Fixes\"",
  #|      "0.0 Paragraph 6-24"
  #|    ]
  #|  }
  #|}

///|
let fixture_reply_too_large : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply_base64": "eyJwYXJ0cyI6W119ICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICA=",
  #|  "limits": {
  #|    "bytes": 1000
  #|  },
  #|  "expected": {
  #|    "Error": "TooManyBytes 1001 1000"
  #|  }
  #|}

///|
let fixture_scheme_name_not_valid : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": "Paragraph",
  #|        "selector": {
  #|          "Scheme": {
  #|            "scheme": "a b",
  #|            "value": "x"
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Error": "InvalidSchemeName $.parts[0].selector.Scheme.scheme a b InvalidCharacter"
  #|  }
  #|}

///|
let fixture_section_without_a_title : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": {
  #|          "Section": {
  #|            "level": 1
  #|          }
  #|        },
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 0,
  #|            "end": 24
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Error": "InvalidOutline MissingSectionTitle 0"
  #|  }
  #|}

///|
let fixture_selector_in_a_named_scheme : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": "Paragraph",
  #|        "selector": {
  #|          "Scheme": {
  #|            "scheme": "office.selector/1",
  #|            "value": "slide[2]"
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Outline": [
  #|      "0 Paragraph office.selector/1:slide[2]"
  #|    ]
  #|  }
  #|}

///|
let fixture_tag_field : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": {
  #|          "kind": "section",
  #|          "level": 2
  #|        },
  #|        "title": "Fixes",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 0,
  #|            "end": 24
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Error": "WrongCaseForm $.parts[0].kind"
  #|  }
  #|}

///|
let fixture_title_on_a_paragraph : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": "Paragraph",
  #|        "title": "Intro",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 0,
  #|            "end": 5
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Error": "InvalidOutline UnexpectedTitle 0"
  #|  }
  #|}

///|
let fixture_title_that_is_a_number : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": {
  #|          "Section": {
  #|            "level": 1
  #|          }
  #|        },
  #|        "title": 7,
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 0,
  #|            "end": 24
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Error": "WrongValue $.parts[0].title Text"
  #|  }
  #|}

///|
let fixture_too_many_parts : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": "Paragraph",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 0,
  #|            "end": 5
  #|          }
  #|        }
  #|      },
  #|      {
  #|        "kind": "Paragraph",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 6,
  #|            "end": 8
  #|          }
  #|        }
  #|      },
  #|      {
  #|        "kind": "Paragraph",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 9,
  #|            "end": 14
  #|          }
  #|        }
  #|      },
  #|      {
  #|        "kind": "Paragraph",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 15,
  #|            "end": 17
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "limits": {
  #|    "parts": 3
  #|  },
  #|  "expected": {
  #|    "Error": "TooManyParts 3"
  #|  }
  #|}

///|
let fixture_two_case_forms : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": "Paragraph",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 0,
  #|            "end": 5
  #|          }
  #|        }
  #|      },
  #|      {
  #|        "kind": {
  #|          "Section": {
  #|            "level": 2
  #|          }
  #|        },
  #|        "title": "No crash",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 6,
  #|            "end": 24
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Outline": [
  #|      "0 Paragraph 0-5",
  #|      "1 Section 2 6-24 \"No crash\""
  #|    ]
  #|  }
  #|}

///|
let fixture_two_sections_in_their_order : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": {
  #|          "Section": {
  #|            "level": 1
  #|          }
  #|        },
  #|        "title": "Fixes",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 0,
  #|            "end": 10
  #|          }
  #|        }
  #|      },
  #|      {
  #|        "kind": {
  #|          "Section": {
  #|            "level": 1
  #|          }
  #|        },
  #|        "title": "Start",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 10,
  #|            "end": 24
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Outline": [
  #|      "0 Section 1 0-10 \"Fixes\"",
  #|      "1 Section 1 10-24 \"Start\""
  #|    ]
  #|  }
  #|}

///|
let fixture_unknown_key : String =
  #|{
  #|  "request": {
  #|    "media_type": "text/x-team-notes",
  #|    "text": "Fixes\nNo crash on start."
  #|  },
  #|  "reply": {
  #|    "parts": [
  #|      {
  #|        "kind": "Paragraph",
  #|        "origin": "guest",
  #|        "selector": {
  #|          "TextSpan": {
  #|            "start": 0,
  #|            "end": 5
  #|          }
  #|        }
  #|      }
  #|    ]
  #|  },
  #|  "expected": {
  #|    "Error": "UnknownKey $.parts[0] origin"
  #|  }
  #|}

///|
/// The conformance fixtures of the outline call: the name of each file and
/// its text, in the order of the names.
pub let outline_fixtures : ReadOnlyArray[(String, String)] = [
  ("byte-order-mark.json", fixture_byte_order_mark),
  ("bytes-not-utf8.json", fixture_bytes_not_utf8),
  ("character-outside-the-bmp.json", fixture_character_outside_the_bmp),
  ("custom-kind-without-a-name.json", fixture_custom_kind_without_a_name),
  ("custom-kind.json", fixture_custom_kind),
  ("end-before-the-start.json", fixture_end_before_the_start),
  ("integer-in-a-different-form.json", fixture_integer_in_a_different_form),
  ("key-two-times.json", fixture_key_two_times),
  ("negative-start.json", fixture_negative_start),
  ("nesting-over-the-limit.json", fixture_nesting_over_the_limit),
  ("null-title.json", fixture_null_title),
  ("number-with-a-fraction.json", fixture_number_with_a_fraction),
  ("one-part-not-valid.json", fixture_one_part_not_valid),
  ("outline-at-the-depth-limit.json", fixture_outline_at_the_depth_limit),
  ("part-outside-its-parent.json", fixture_part_outside_its_parent),
  ("part-without-a-selector.json", fixture_part_without_a_selector),
  ("parts-too-deep.json", fixture_parts_too_deep),
  (
    "range-after-the-end-of-the-text.json", fixture_range_after_the_end_of_the_text,
  ),
  ("reply-of-the-example.json", fixture_reply_of_the_example),
  ("reply-too-large.json", fixture_reply_too_large),
  ("scheme-name-not-valid.json", fixture_scheme_name_not_valid),
  ("section-without-a-title.json", fixture_section_without_a_title),
  ("selector-in-a-named-scheme.json", fixture_selector_in_a_named_scheme),
  ("tag-field.json", fixture_tag_field),
  ("title-on-a-paragraph.json", fixture_title_on_a_paragraph),
  ("title-that-is-a-number.json", fixture_title_that_is_a_number),
  ("too-many-parts.json", fixture_too_many_parts),
  ("two-case-forms.json", fixture_two_case_forms),
  ("two-sections-in-their-order.json", fixture_two_sections_in_their_order),
  ("unknown-key.json", fixture_unknown_key),
]
