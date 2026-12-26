// Optional test with the unmodified OHDSI SqlRender jar, Java 11+.
import org.ohdsi.sql.SqlRender;
import org.ohdsi.sql.SqlTranslate;
import java.nio.charset.StandardCharsets;
class Render {
  public static void main(String[] args) throws Exception {
    String sql = new String(System.in.readAllBytes(), StandardCharsets.UTF_8);
    String bound = SqlRender.renderSql(sql,new String[]{"cohort_database_schema","cohort_table"},new String[]{"pilot","portable_cohort"});
    System.out.println(SqlTranslate.translateSql(bound, "postgresql"));
  }
}
