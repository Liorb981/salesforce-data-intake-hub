/**
 * Turns an uploaded CSV file into staging rows (Raw_Policy__c or Raw_Pension__c)
 * under an Import_Batch__c. Called from the Data Intake Wizard screen flow.
 *
 * Which column goes to which field is not hard-coded: it is read from
 * Data_Source__c.Column_Mapping__c ("header=Field_API_Name", one per line),
 * so a new carrier is onboarded by configuration.
 * Validation and loading happen afterwards in the record-triggered flows.
 */
public with sharing class CsvImportService {

    public class Request {
        @InvocableVariable(label='Uploaded file IDs' required=true)
        public List<String> contentDocumentIds;
        @InvocableVariable(label='Import batch ID' required=true)
        public Id importBatchId;
    }

    public class Result {
        @InvocableVariable(label='Rows created')
        public Integer rowsCreated = 0;
        @InvocableVariable(label='Error message')
        public String errorMessage;
    }

    @InvocableMethod(label='Parse CSV into staging rows'
                     description='Reads the uploaded CSV and creates raw rows under the import batch, using the column mapping of its data source')
    public static List<Result> importFiles(List<Request> requests) {
        List<Result> results = new List<Result>();
        for (Request req : requests) {
            results.add(importOne(req));
        }
        return results;
    }

    private static Result importOne(Request req) {
        Result res = new Result();
        if (req.contentDocumentIds == null || req.contentDocumentIds.isEmpty()) {
            res.errorMessage = 'לא הועלה קובץ';
            return res;
        }

        Import_Batch__c batch = [
            SELECT Id, Data_Source__r.Source_Type__c, Data_Source__r.Column_Mapping__c
            FROM Import_Batch__c WHERE Id = :req.importBatchId
        ];
        Map<String, String> mapping = parseMapping(batch.Data_Source__r.Column_Mapping__c);
        if (mapping.isEmpty()) {
            res.errorMessage = 'למקור הנתונים לא הוגדר מיפוי עמודות';
            return res;
        }
        String objectName = batch.Data_Source__r.Source_Type__c == 'מסלקה' ? 'Raw_Pension__c' : 'Raw_Policy__c';
        Schema.SObjectType rowType = Schema.getGlobalDescribe().get(objectName);

        List<SObject> rows = new List<SObject>();
        for (ContentVersion file : [
            SELECT VersionData FROM ContentVersion
            WHERE ContentDocumentId IN :req.contentDocumentIds AND IsLatest = true
        ]) {
            String text = file.VersionData.toString().removeStart('\uFEFF');   // strip Excel's BOM
            List<List<String>> lines = parseCsv(text);
            if (lines.isEmpty()) continue;

            List<String> header = lines[0];
            for (Integer r = 1; r < lines.size(); r++) {
                List<String> line = lines[r];
                if (line.size() == 1 && String.isBlank(line[0])) continue;      // empty line
                SObject row = rowType.newSObject();
                row.put('Import_Batch__c', batch.Id);
                for (Integer c = 0; c < header.size() && c < line.size(); c++) {
                    String field = mapping.get(header[c].trim());
                    String value = line[c].trim();
                    if (field != null && String.isNotBlank(value)) {
                        row.put(field, value);
                    }
                }
                rows.add(row);
            }
        }

        try {
            insert rows;      // record-triggered flows validate and load each row
            res.rowsCreated = rows.size();
        } catch (Exception e) {
            res.errorMessage = e.getMessage();
        }
        return res;
    }

    /** "header=Field__c" per line → map of header to field API name. */
    @TestVisible
    private static Map<String, String> parseMapping(String config) {
        Map<String, String> result = new Map<String, String>();
        if (String.isBlank(config)) return result;
        for (String line : config.split('\n')) {
            Integer eq = line.lastIndexOf('=');
            if (eq > 0) {
                result.put(line.substring(0, eq).trim(), line.substring(eq + 1).trim());
            }
        }
        return result;
    }

    /** Minimal CSV parser: commas, quoted fields, escaped quotes ("") and CRLF. */
    @TestVisible
    private static List<List<String>> parseCsv(String text) {
        List<List<String>> lines = new List<List<String>>();
        List<String> line = new List<String>();
        String field = '';
        Boolean inQuotes = false;
        Integer n = text.length();
        for (Integer i = 0; i < n; i++) {
            String ch = text.substring(i, i + 1);
            if (inQuotes) {
                if (ch == '"') {
                    if (i + 1 < n && text.substring(i + 1, i + 2) == '"') { field += '"'; i++; }
                    else { inQuotes = false; }
                } else {
                    field += ch;
                }
            } else if (ch == '"') {
                inQuotes = true;
            } else if (ch == ',') {
                line.add(field); field = '';
            } else if (ch == '\n') {
                line.add(field); lines.add(line);
                line = new List<String>(); field = '';
            } else if (ch != '\r') {
                field += ch;
            }
        }
        if (field != '' || !line.isEmpty()) {
            line.add(field); lines.add(line);
        }
        return lines;
    }
}
