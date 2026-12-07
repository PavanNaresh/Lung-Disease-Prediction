
package com.lungdisease.backend.service;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.Map;

import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;

import com.mathworks.engine.MatlabEngine;
import com.mathworks.matlab.types.Struct;

@Service
public class MatlabPredictionService {

    private static final String MATLAB_FOLDER =
        "D:/PROJECTS/Mini Project/MedicalImageProject/"
        + "LungDiseaseProject/matlab";

    public Map<String, Object> predict(MultipartFile file)
            throws Exception {

        if (file == null || file.isEmpty()) {
            throw new IllegalArgumentException(
                "Please upload an X-ray image."
            );
        }

        Path tempImage = Files.createTempFile("xray-", ".png");

        try {
            Files.write(tempImage, file.getBytes());

            MatlabEngine matlab = MatlabEngine.startMatlab(
                new String[] {"-nodesktop", "-nosplash"}
            );

            try {
                String matlabFolder =
                    MATLAB_FOLDER.replace("'", "''");
                matlab.eval("cd('" + matlabFolder + "')");

                String imagePath = tempImage.toAbsolutePath()
                    .toString()
                    .replace("\\", "/")
                    .replace("'", "''");

                matlab.eval(
                    "result = predictXray('" + imagePath + "')"
                );

                Struct result =
                    (Struct) matlab.getVariable("result");

                Map<String, Object> response =
                    new LinkedHashMap<>();

                response.put("disease", result.get("disease"));
                response.put("confidence", result.get("confidence"));
                response.put("classScores", result.get("classScores"));

                // Encode the enhanced X-ray as a PNG data URL.
                matlab.eval(
                    "imwrite(result.enhancedImage, " +
                    "'enhanced-xray-response.png')"
                );

                Path enhancedPath =
                    Path.of(MATLAB_FOLDER, "enhanced-xray-response.png");

                try {
                    response.put(
                        "enhancedImage",
                        "data:image/png;base64," +
                        Base64.getEncoder().encodeToString(
                            Files.readAllBytes(enhancedPath)
                        )
                    );
                } finally {
                    Files.deleteIfExists(enhancedPath);
                }

                // Grad-CAM overlay is optional (e.g. Normal prediction).
                Object overlay = result.get("overlay");

                if (overlay != null) {
                    matlab.eval(
                        "imwrite(result.overlay, " +
                        "'affected-xray-response.png')"
                    );

                    Path overlayPath =
                        Path.of(MATLAB_FOLDER, "affected-xray-response.png");

                    try {
                        response.put(
                            "affectedImage",
                            "data:image/png;base64," +
                            Base64.getEncoder().encodeToString(
                                Files.readAllBytes(overlayPath)
                            )
                        );
                    } finally {
                        Files.deleteIfExists(overlayPath);
                    }
                } else {
                    response.put("affectedImage", null);
                }

                response.put(
                    "localizationNote",
                    "The highlighted area is an experimental Grad-CAM " +
                    "visualization and is not a validated disease location."
                );

                response.put(
                    "message",
                    "Educational prototype output; not a clinical diagnosis."
                );

                return response;

            } finally {
                matlab.close();
            }

        } finally {
            Files.deleteIfExists(tempImage);
        }
    }
}
