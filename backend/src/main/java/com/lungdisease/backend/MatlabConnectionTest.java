
package com.lungdisease.backend;

import com.mathworks.engine.MatlabEngine;
import com.mathworks.matlab.types.Struct;

public class MatlabConnectionTest {

    private static String escapeMatlabString(String value) {
        return value.replace("\\", "/").replace("'", "''");
    }

    public static void main(String[] args) throws Exception {
        MatlabEngine matlab = MatlabEngine.startMatlab();

        try {
            String matlabFolder =
                "D:/PROJECTS/Mini Project/MedicalImageProject/"
                + "LungDiseaseProject/matlab";

            String imagePath =
                "D:/PROJECTS/Mini Project/MedicalImageProject/"
                + "matlab/dataset_source/Tuberculosis/Normal-1186.png";

            matlab.eval("cd('" + escapeMatlabString(matlabFolder) + "')");
            matlab.eval("result = predictXray('" + escapeMatlabString(imagePath) + "')");

            Struct result = (Struct) matlab.getVariable("result");

            Object disease = result.get("disease");
            Object confidence = result.get("confidence");
            Object areaPercent = result.get("areaPercent");
            Object region = result.get("region");

            System.out.println("Disease: " + disease);
            System.out.println("Confidence: " + confidence);
            System.out.println("Estimated affected area (%): " + areaPercent);
            System.out.println("Estimated region: " + region);

        } finally {
            matlab.close();
        }
    }
}
