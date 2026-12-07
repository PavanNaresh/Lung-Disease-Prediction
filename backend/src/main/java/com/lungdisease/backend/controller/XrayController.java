package com.lungdisease.backend.controller;

import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.CrossOrigin;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;

import com.lungdisease.backend.service.MatlabPredictionService;

@CrossOrigin(origins = "http://localhost:5173")
@RestController
@RequestMapping("/api/xray")
public class XrayController {

    private final MatlabPredictionService matlabPredictionService;

    public XrayController(MatlabPredictionService matlabPredictionService) {
        this.matlabPredictionService = matlabPredictionService;
    }

    @PostMapping(value = "/upload", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public Object uploadXray(@RequestParam("file") MultipartFile file)
            throws Exception {

        if (file == null || file.isEmpty()) {
            throw new IllegalArgumentException("Please upload an X-ray image.");
        }

        return matlabPredictionService.predict(file);
    }
}