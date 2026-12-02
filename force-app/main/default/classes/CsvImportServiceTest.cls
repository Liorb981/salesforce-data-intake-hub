@IsTest
private class CsvImportServiceTest {

    @TestSetup
    static void setup() {
        Data_Source__c source = new Data_Source__c(
            Name = 'Test carrier - production', Source_Type__c = 'פרודוקציה', Carrier__c = 'Test carrier',
            Date_Format__c = 'DD/MM/YYYY', Name_Order__c = 'שם פרטי תחילה',
            Column_Mapping__c = 'Policy=Policy_Number_Raw__c\nID=ID_Raw__c\nName=Full_Name_Raw__c\nEnd=End_Date_Raw__c');
        insert source;
        insert new Import_Batch__c(Data_Source__c = source.Id);
    }

    static Id uploadCsv(String body, Id batchId) {
        ContentVersion cv = new ContentVersion(Title = 'test', PathOnClient = 'test.csv',
            VersionData = Blob.valueOf(body), FirstPublishLocationId = batchId);
        insert cv;
        return [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
    }

    static CsvImportService.Result run(List<String> docIds, Id batchId) {
        CsvImportService.Request req = new CsvImportService.Request();
        req.contentDocumentIds = docIds;
        req.importBatchId = batchId;
        return CsvImportService.importFiles(new List<CsvImportService.Request>{ req })[0];
    }

    @IsTest
    static void createsOneRawRowPerLine() {
        Id batchId = [SELECT Id FROM Import_Batch__c LIMIT 1].Id;
        String csv = '\uFEFFPolicy,ID,Name,End\r\n'
                   + 'P-1,016784431,"Peretz, Amit",22/12/2026\r\n'
                   + 'P-2,149794190,Itai Shapira,28/07/2027\r\n';
        Id docId = uploadCsv(csv, batchId);

        Test.startTest();
        CsvImportService.Result res = run(new List<String>{ docId }, batchId);
        Test.stopTest();

        Assert.areEqual(2, res.rowsCreated, 'one row per CSV line');
        Assert.isNull(res.errorMessage);
        Raw_Policy__c first = [SELECT Policy_Number_Raw__c, ID_Raw__c, Full_Name_Raw__c FROM Raw_Policy__c
                               WHERE Policy_Number_Raw__c = 'P-1'];
        Assert.areEqual('016784431', first.ID_Raw__c, 'leading zero kept as text');
        Assert.areEqual('Peretz, Amit', first.Full_Name_Raw__c, 'quoted comma kept inside the field');
    }

    @IsTest
    static void reportsMissingFile() {
        Id batchId = [SELECT Id FROM Import_Batch__c LIMIT 1].Id;
        CsvImportService.Result res = run(new List<String>(), batchId);
        Assert.areEqual(0, res.rowsCreated);
        Assert.isNotNull(res.errorMessage);
    }

    @IsTest
    static void reportsMissingMapping() {
        Data_Source__c source = [SELECT Id FROM Data_Source__c LIMIT 1];
        source.Column_Mapping__c = null;
        update source;
        Id batchId = [SELECT Id FROM Import_Batch__c LIMIT 1].Id;
        Id docId = uploadCsv('Policy\nP-1\n', batchId);
        CsvImportService.Result res = run(new List<String>{ docId }, batchId);
        Assert.areEqual(0, res.rowsCreated);
        Assert.isNotNull(res.errorMessage);
    }

    @IsTest
    static void parsesEscapedQuotes() {
        List<List<String>> lines = CsvImportService.parseCsv('a,"say ""hi""",c');
        Assert.areEqual('say "hi"', lines[0][1]);
    }
}
