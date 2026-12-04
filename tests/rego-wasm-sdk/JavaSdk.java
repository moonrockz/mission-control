// Runs each case in the Java SDK with both modules, with the compiler and with the interpreter of Endive.
// `java.test.mjs` compares the results.
//
// Usage: java JavaSdk <cases> <modules> <results.json>

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.io.File;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import org.openpolicyagent.wasm.OpaBuiltin;
import org.openpolicyagent.wasm.OpaPolicy;

public class JavaSdk {
  private static final ObjectMapper JSON = new ObjectMapper();

  /** The function of a host builtin: each call takes the next answer, and the last one stays. */
  private static final class Answers {
    private final JsonNode spec;
    private int next = 0;

    Answers(JsonNode spec) {
      this.spec = spec;
    }

    JsonNode call(JsonNode... args) {
      if (spec.path("echo").asBoolean()) {
        ArrayNode echo = JSON.createArrayNode();
        Arrays.stream(args).forEach(echo::add);
        return echo;
      }
      JsonNode answers = spec.get("answers");
      return answers.get(Math.min(next++, answers.size() - 1));
    }
  }

  private static OpaBuiltin.Builtin builtin(String name, JsonNode spec) {
    Answers answers = new Answers(spec);
    switch (spec.get("arity").asInt()) {
      case 0:
        return OpaBuiltin.from(name, (instance) -> answers.call());
      case 1:
        return OpaBuiltin.from(name, (instance, a) -> answers.call(a));
      case 2:
        return OpaBuiltin.from(name, (instance, a, b) -> answers.call(a, b));
      case 3:
        return OpaBuiltin.from(name, (instance, a, b, c) -> answers.call(a, b, c));
      default:
        return OpaBuiltin.from(name, (instance, a, b, c, d) -> answers.call(a, b, c, d));
    }
  }

  private static OpaPolicy load(Path module, JsonNode spec, boolean compiler) {
    List<OpaBuiltin.Builtin> builtins = new ArrayList<>();
    for (var entry : spec.path("builtins").properties()) {
      builtins.add(builtin(entry.getKey(), entry.getValue()));
    }
    var builder = OpaPolicy.builder().withPolicy(module);
    if (!compiler) {
      builder = builder.disableCompiler();
    }
    if (!builtins.isEmpty()) {
      builder = builder.addBuiltins(builtins.toArray(new OpaBuiltin.Builtin[0]));
    }
    OpaPolicy policy = builder.build();
    return spec.has("data") ? policy.data(spec.get("data").toString()) : policy;
  }

  /** The same form as `outcome` in `cases.mjs`. */
  private static ObjectNode evaluate(OpaPolicy policy, JsonNode evaluation) {
    ObjectNode outcome = JSON.createObjectNode();
    try {
      policy.entrypoint(evaluation.get("entrypoint").asText());
      String text = evaluation.has("input")
          ? policy.evaluate(evaluation.get("input").toString())
          : policy.evaluate();
      JsonNode rows = JSON.readTree(text);
      if (!rows.isEmpty()) {
        outcome.set("result", rows.get(0).get("result"));
      }
    } catch (Throwable error) {
      StringBuilder message = new StringBuilder();
      for (Throwable cause = error; cause != null; cause = cause.getCause()) {
        message.append(cause).append('\n');
      }
      outcome.put("error", message.toString());
    }
    return outcome;
  }

  private static ArrayNode run(Path module, JsonNode spec, boolean compiler) {
    ArrayNode outcomes = JSON.createArrayNode();
    OpaPolicy policy = load(module, spec, compiler);
    for (JsonNode evaluation : spec.get("evaluations")) {
      // `evaluate()` uses the last input again, so a call without an input needs a new instance.
      boolean fresh = !evaluation.has("input") && !outcomes.isEmpty();
      outcomes.add(evaluate(fresh ? load(module, spec, compiler) : policy, evaluation));
    }
    return outcomes;
  }

  public static void main(String[] args) throws Exception {
    ObjectNode results = JSON.createObjectNode();
    File[] cases = new File(args[0]).listFiles(File::isDirectory);
    Arrays.sort(cases);
    for (String mode : List.of("compiler", "interpreter")) {
      for (String kind : List.of("policy", "opa")) {
        ObjectNode group = results.putObject(kind + " " + mode);
        for (File folder : cases) {
          JsonNode spec = JSON.readTree(new File(folder, "case.json"));
          Path module = Path.of(args[1], kind, folder.getName() + ".wasm");
          group.set(folder.getName(), run(module, spec, mode.equals("compiler")));
        }
      }
    }
    JSON.writeValue(new File(args[2]), results);
  }
}
