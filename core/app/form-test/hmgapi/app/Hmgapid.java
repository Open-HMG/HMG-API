package hmgapi.app;
final class Hmgapid {
    static final class Result { int code; String output = ""; Result(int c, String o) { code = c; output = o; } }
    static Result call(String... args) throws java.io.IOException { return FormTest.engine(args); }
}
